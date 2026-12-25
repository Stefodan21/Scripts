#!/bin/bash
# Installs and configures a Kubernetes control node, initializes
# the cluster, and generates the worker node join command.

# Error handling
set -euo pipefail

NODE_NAME="control"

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


# Enable cgroups v1 compatibility for older Linux distributions
# such as Ubuntu 20.04. Newer distributions use cgroups v2 by
# default and do not require this workaround.
# Skip the SystemVerification preflight check to allow initialization.

cat > kubeadm-config.yaml <<EOF
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
failCgroupV1: false
EOF

sudo kubeadm init --config kubeadm-config.yaml --ignore-preflight-errors=SystemVerification

    

# Generate the worker node join command
sudo kubeadm token create --print-join-command

#CNI networking plugin installation
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests/calico.yaml

# Wait for Calico pods to be ready
kubectl wait --for=condition=ready pod --all -n kube-system --timeout=300s

echo "Calico CNI plugin installation completed."
