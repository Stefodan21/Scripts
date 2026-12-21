#!/usr/bin/env bash
set -euo pipefail

# Ubuntu Kubernetes worker node setup (Kubernetes v1.38).
# Usage: sudo bash setup_k8s_worker.sh [join-command-file]
# Optional file contains the complete kubeadm join command (chmod 600).
[[ $EUID -eq 0 ]] || { echo 'Run with sudo' >&2; exit 1; }
command -v apt-get >/dev/null || { echo 'Ubuntu/Debian apt-get required' >&2; exit 1; }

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
  curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.38/deb/Release.key | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
fi
chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg
cat > /etc/apt/sources.list.d/kubernetes.list <<'REPO'
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.38/deb/ /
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
  bash "$1"
else
  echo 'Worker setup complete. Run the kubeadm join command from your control plane on this worker.'
fi
