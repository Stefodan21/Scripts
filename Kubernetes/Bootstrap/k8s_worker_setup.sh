#!/bin/bash
# Installs and configures a Kubernetes worker node and joins it to the cluster.

# Error handling
set -euo pipefail

NODE_NAME="worker1"

# Require root privileges
if [[ $EUID -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
fi

# Set the hostname
sudo hostnamectl set-hostname k8s-$NODE_NAME

# Configure kernel modules
cat <<EOF | sudo tee /etc/modules-load.d/containerd.conf
overlay
br_netfilter
EOF

sudo modprobe overlay
sudo modprobe br_netfilter

# Configure network forwarding
cat <<EOF | sudo tee /etc/sysctl.d/99-kubernetes-cri.conf
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward                = 1
net.bridge.bridge-nf-call-ip6tables = 1
EOF

sudo sysctl --system

# Install and configure containerd
sudo apt-get update && sudo apt-get install -y containerd
sudo mkdir -p /etc/containerd
sudo containerd config default | sudo tee /etc/containerd/config.toml
sudo systemctl restart containerd

# Disable swap
sudo swapoff -a
sudo cat /etc/fstab

# Install Kubernetes dependencies
sudo apt-get update && sudo apt-get install -y apt-transport-https curl

# Configure the Kubernetes repository
sudo mkdir -p -m 755 /etc/apt/keyrings

curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.38/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

ls -l /etc/apt/keyrings/kubernetes-apt-keyring.gpg

echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.38/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list

sudo apt-get update
cat /etc/apt/sources.list.d/kubernetes.list

# Install Kubernetes packages
sudo apt-get install -y kubelet kubeadm kubectl

# Verify installed versions
kubeadm version
kubectl version --client
kubelet --version

# Enable and start kubelet
sudo systemctl enable kubelet
sudo systemctl start kubelet


#add --ignore-preflight-errors=SystemVerification to the kubeadm join command if needed for older Linux distributions with cgroups v1 compatibility issues
