# Kubernetes Cluster Setup Checklist

## 1. Prepare all nodes
- [ ] Identify the control plane and worker nodes.
- [ ] Configure unique hostnames and identify private IP addresses.
- [ ] Edit `/etc/hosts` on each node to map IP addresses to hostnames.
- [ ] Verify connectivity between nodes using `ping` and check required Kubernetes ports.

## 2. Run setup scripts
- [ ] Run the control plane setup script on the control node.
- [ ] Run the worker setup script on each worker.
- [ ] Verify swap is disabled (unless explicitly configured for Kubernetes).
- [ ] Verify required kernel modules and networking parameters.
- [ ] Verify containerd is running and configured with the systemd cgroup driver.
- [ ] Verify Kubernetes tools are installed.

## 3. Check cgroups on every node

```bash
stat -fc %T /sys/fs/cgroup
```

- [ ] `cgroup2fs`: cgroups v2 — proceed with standard initialization.
- [ ] `tmpfs`: typically cgroups v1 — verify the hierarchy and Kubernetes version compatibility.

For a legacy cgroups v1 environment, if supported by the installed Kubernetes version, create `kubeadm-config.yaml` on the control plane:

```yaml
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
failCgroupV1: false
```

## 4. Initialize the control plane

- [ ] For cgroups v2, initialize normally:

```bash
sudo kubeadm init
```

- [ ] For compatible cgroups v1 environments, initialize with the configuration file. Only bypass SystemVerification after confirming the failure is specifically related to cgroups v1:

```bash
sudo kubeadm init --config kubeadm-config.yaml --ignore-preflight-errors=SystemVerification
```

- [ ] Confirm initialization succeeds.
- [ ] Copy the generated worker join command. Keep the token private.

## 5. Join worker nodes
- [ ] Run the generated `sudo kubeadm join` command on each worker.
- [ ] On affected cgroups v1 workers only, append the following flag if needed:

```bash
--ignore-preflight-errors=SystemVerification
```

- [ ] Confirm each worker reports successful cluster membership.

## 6. Configure kubectl on the control plane
- [ ] Create the hidden `.kube` directory.
- [ ] Copy the generated `admin.conf` into `.kube/config`.
- [ ] Set ownership and restrict file permissions.

```bash
mkdir -p "$HOME/.kube"
sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"
chmod 600 "$HOME/.kube/config"
```

Without a usable kubeconfig, kubectl may attempt to connect to `localhost:8080` instead of the cluster API server (normally port 6443).

## 7. Configure cluster networking
- [ ] Install a compatible CNI plugin, such as Calico or Flannel.
- [ ] Ensure the pod CIDR matches the CNI requirements; configure it during initialization if required.
- [ ] Verify CoreDNS is running.

## 8. Validate the cluster
- [ ] Verify all expected nodes are present and Ready.
- [ ] Verify system pods are running.
- [ ] Deploy a test workload and verify pod networking and DNS.

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl cluster-info
```

> Prefer cgroups v2 for new clusters. The cgroups v1 workaround is version-dependent and does not fix unrelated system verification failures. The YAML API version must also match the installed kubeadm version.
