#!/usr/bin/env bash
# Install and initialize a Kubernetes control node on Ubuntu/Debian.
# Usage: sudo bash k8s_controlnode.sh [hostname]
set -euo pipefail

NODE_NAME="${1:-k8s-control}"

if [[ $EUID -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
fi

if [[ -f /etc/kubernetes/admin.conf ]]; then
    echo "Control plane already initialized. Run kubeadm token create --print-join-command for a new token."
    exit 0
fi

if [[ $(stat -fc %T /sys/fs/cgroup) != cgroup2fs ]]; then
    echo "This script requires cgroup v2." >&2
    exit 1
fi

# Install dependencies and container runtime.
apt-get update
apt-get install -y curl ca-certificates gnupg containerd

# Recent Kubernetes releases need a modern CRI runtime.
RUNTIME_VERSION="$(containerd --version)"
if [[ ! $RUNTIME_VERSION =~ [[:space:]]v?([0-9]+)\.[0-9]+\.[0-9]+ ]] ||
   (( BASH_REMATCH[1] < 2 )); then
    echo "Install containerd 2.x or newer and rerun; the distribution package is too old." >&2
    exit 1
fi

# Retrieve the latest stable Kubernetes minor version.
K8S_VERSION="$(curl -fsSL https://dl.k8s.io/release/stable.txt | cut -d. -f1,2)"
if [[ ! $K8S_VERSION =~ ^v[0-9]+\.[0-9]+$ ]]; then
    echo "Could not determine the latest stable Kubernetes version." >&2
    exit 1
fi

# Configure the hostname and kernel prerequisites.
hostnamectl set-hostname "$NODE_NAME"
echo overlay > /etc/modules-load.d/kubernetes.conf
modprobe overlay

# Required by kubeadm preflight; does not configure a Pod CIDR or CNI.
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-kubernetes.conf
sysctl -p /etc/sysctl.d/99-kubernetes.conf

# Configure containerd for systemd cgroups.
mkdir -p /etc/containerd
if [[ -f /etc/containerd/config.toml ]]; then
    cp -n /etc/containerd/config.toml /etc/containerd/config.toml.k8s-backup
fi
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl enable containerd
systemctl restart containerd