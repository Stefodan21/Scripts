# Kubernetes Checklist

## 1. Setup — preflight network checks

- [ ] Confirm all servers have unique hostnames and reachable IP addresses.
- [ ] Confirm routing between control-plane and worker nodes (`ip addr`, `ip route`).
- [ ] Check DNS resolution (`getent hosts <hostname>`).
- [ ] Check firewall rules, cloud security groups and network ACLs.
- [ ] Allow the required ports between trusted cluster components only.

| Port | Protocol | Purpose | Required access |
| --- | --- | --- | --- |
| 6443 | TCP | Kubernetes API server | Workers and authorized clients to control plane |
| 2379–2380 | TCP | etcd client and peer traffic | Authorized control-plane/etcd components only |
| 10250 | TCP | Kubelet API | Control plane to nodes |
| 10257 | TCP | Controller manager | Local/control-plane access as configured |
| 10259 | TCP | Scheduler | Local/control-plane access as configured |
| 10256 | TCP | kube-proxy health endpoint | Local or authorized health checks, if needed |
| 30000–32767 | TCP/UDP | Default NodePort range | Intended clients only, if NodePort is used |

- [ ] Check additional CNI-specific ports according to the selected network plugin.
- [ ] Confirm pod and service CIDRs do not overlap existing networks.
- [ ] Confirm DNS and outbound HTTPS access to required package and image registries.

### Test connectivity before joining a worker

Run on the worker (after the API server has started):

```bash
nc -vz -w 5 <control-plane-ip> 6443
```

Run on the control plane to inspect listening ports:

```bash
sudo ss -lntp
```

On RHEL with firewalld:

```bash
sudo firewall-cmd --list-all
```

A timeout may indicate a firewall or routing problem; connection refused may indicate no listener or an active rejection. Do not expose etcd or kubelet publicly or disable the firewall as a blanket fix.

## 2. Setup — node prerequisites

- [ ] Verify time synchronization (`timedatectl status`).
- [ ] Verify swap is disabled unless explicitly configured for Kubernetes (`swapon --show`).
- [ ] Verify required kernel modules and networking sysctls for the chosen runtime/CNI.
- [ ] Verify container runtime is running and CRI is available (`sudo crictl info`).
- [ ] Verify kubelet and kubeadm versions are compatible (`kubelet --version`, `kubeadm version`).
- [ ] Verify kubelet and runtime cgroup drivers match.

## 3. Setup — initialize and join (kubeadm)

- [ ] Initialize the control plane with the correct advertised address and network settings.
- [ ] Configure kubectl access and install the selected CNI.
- [ ] Verify API server connectivity from each worker on TCP 6443.
- [ ] Verify the join token is valid (`sudo kubeadm token list` on control plane).
- [ ] Generate a fresh join command if necessary (`sudo kubeadm token create --print-join-command`). Keep the token private.
- [ ] Join workers using the generated command, including the CA certificate hash.
- [ ] Verify all nodes become Ready (`kubectl get nodes -o wide`).

## 4. Troubleshooting — services and cluster health

- [ ] Check kubelet: `sudo systemctl status kubelet`
- [ ] Inspect kubelet logs: `sudo journalctl -u kubelet -b -n 100 --no-pager`
- [ ] Check containerd, if used: `sudo systemctl status containerd`
- [ ] Inspect runtime logs: `sudo journalctl -u containerd -b -n 100 --no-pager`
- [ ] Inspect containers even if kubectl is unavailable: `sudo crictl ps -a`
- [ ] Check API readiness: `kubectl get --raw='/readyz?verbose'`
- [ ] Check system pods: `kubectl get pods -n kube-system -o wide`
- [ ] Check cluster events: `kubectl get events -A --sort-by=.metadata.creationTimestamp`
- [ ] Inspect unhealthy nodes: `kubectl describe node <node-name>`
- [ ] Inspect unhealthy pods: `kubectl describe pod <pod-name> -n <namespace>`
- [ ] Inspect pod logs: `kubectl logs <pod-name> -n <namespace>`

## References

- [Kubernetes ports and protocols](https://kubernetes.io/docs/reference/networking/ports-and-protocols/)
- [Installing kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/)
- [Troubleshooting kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/troubleshooting-kubeadm/)