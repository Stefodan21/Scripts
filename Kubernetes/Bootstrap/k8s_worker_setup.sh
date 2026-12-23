#!/usr/bin/env bash
set -euo pipefail

# Ubuntu Kubernetes worker node setup (default Kubernetes v1.38).
# Usage: sudo bash k8s_worker_setup.sh [join-command-file]
#        sudo K8S_VERSION=v1.37 bash k8s_worker_setup.sh [join-command-file]
# Optional file contains the complete kubeadm join command (chmod 600).
K8S_VERSION="${K8S_VERSION:-v1.38}"

[[ $EUID -eq 0 ]] || { echo 'Run with sudo' >&2; exit 1; }
command -v apt-get >/dev/null || { echo 'Ubuntu/Debian apt-get required' >&2; exit 1; }
[[ $K8S_VERSION =~ ^v[0-9]+\.[0-9]+$ ]] || { echo "K8S_VERSION must be a minor version like v1.38 (got '$K8S_VERSION')" >&2; exit 1; }

# Run the single `kubeadm join ...` command in the file without passing its contents to a shell.
run_join_file() {
  local -a cmds args
  local arg
  mapfile -t cmds < <(tr -d '\r' < "$1" \
    | sed -e ':a' -e '/\\[[:space:]]*$/N; s/\\[[:space:]]*\n/ /; ta' \
    | grep -vE '^[[:space:]]*(#|$)')
  [[ ${#cmds[@]} -eq 1 ]] || { echo 'Join file must contain exactly one kubeadm join command' >&2; return 1; }
  read -r -a args <<< "${cmds[0]}"
  [[ ${args[0]:-} == sudo ]] && args=("${args[@]:1}")
  [[ ${args[0]:-} == kubeadm && ${args[1]:-} == join && ${#args[@]} -gt 2 ]] \
    || { echo 'Join file must contain a kubeadm join command' >&2; return 1; }
  for arg in "${args[@]:2}"; do
    [[ $arg =~ ^[][A-Za-z0-9._:/=,-]+$ ]] || { echo "Unsupported argument in join file: $arg" >&2; return 1; }
  done
  "${args[@]}"
}

cat > /etc/modules-load.d/k8s.conf <<'MOD'
overlay
br_netfilter
MOD
modprobe overlay
modprobe br_netfilter
cat > /etc/sysctl.d/99-kubernetes-cri.conf <<'SYS'
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
SYS
sysctl --system
swapoff -a
cp -n /etc/fstab /etc/fstab.k8s-backup
sed -i -E '/^[[:space:]]*[^#[:space:]].*[[:space:]]swap[[:space:]]/s/^/#/' /etc/fstab

apt-get update
apt-get install -y ca-certificates curl gpg containerd
mkdir -p /etc/containerd
if [[ ! -s /etc/containerd/config.toml ]]; then
  containerd config default > /etc/containerd/config.toml
fi
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/g' /etc/containerd/config.toml
systemctl enable --now containerd
systemctl restart containerd

install -d -m 755 /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/kubernetes-apt-keyring.gpg ]]; then
  curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/Release.key" | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
fi
chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg
cat > /etc/apt/sources.list.d/kubernetes.list <<REPO
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/ /
REPO
apt-get update
apt-get install -y kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl
systemctl enable kubelet
kubeadm version

if [[ -f /etc/kubernetes/kubelet.conf ]]; then
  echo 'Node already appears joined; skipping join.'
elif [[ $# -gt 0 ]]; then
  [[ -f "$1" ]] || { echo 'Join command file not found' >&2; exit 1; }
  echo 'Running join command from supplied file.'

  run_join_file "$1"
else
  echo 'Worker setup complete. Run the kubeadm join command from your control plane on this worker.'
fi
