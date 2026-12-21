#!/usr/bin/env bash
# Install Kubernetes v1.38 prerequisites and tools on Ubuntu/Debian.
# Usage: sudo bash setup_kubernetes.sh [hostname]
set -euo pipefail

# K8S_VERSION="v1.38"
# NODE_NAME="${1:-k8s-control}"

if [[ $EUID -ne 0 ]]; then
  echo 'Run this script with sudo.' >&2
  exit 1
fi

if ! command -v apt-get >/dev/null; then
  echo 'This script requires an Ubuntu/Debian apt-based system.' >&2
  exit 1
fi

# Set this node's hostname. Edit /etc/hosts separately for other nodes.
# hostnamectl set-hostname "$NODE_NAME"

# Load kernel modules now and at boot.
cat > /etc/modules-load.d/containerd.conf <<'MODULES'
overlay
br_netfilter
MODULES
modprobe overlay
modprobe br_netfilter

# Allow forwarding and bridge traffic processing.
cat > /etc/sysctl.d/99-kubernetes-cri.conf <<'SYSCTL'
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
SYSCTL
sysctl --system

# Install containerd and configure its systemd cgroup driver.
apt-get update
apt-get install -y containerd curl ca-certificates gnupg apt-transport-https
mkdir -p /etc/containerd
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl enable --now containerd
systemctl restart containerd

# Disable swap now and comment active swap entries in fstab for reboot persistence.
swapoff -a
cp -n /etc/fstab /etc/fstab.k8s-backup
sed -i -E '/^[[:space:]]*[^#[:space:]].*[[:space:]]swap[[:space:]]/s/^/# disabled for Kubernetes: /' /etc/fstab

# Install Kubernetes packages from the versioned official repository.
install -d -m 0755 /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/Release.key" | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
chmod 0644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg
printf 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/%s/deb/ /\n' "$K8S_VERSION" > /etc/apt/sources.list.d/kubernetes.list
apt-get update
apt-get install -y kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl
systemctl enable kubelet

# Confirm installed versions.
kubeadm version
kubectl version --client
kubelet --version
printf '\nInstallation complete. This does not initialize a cluster.\n'
