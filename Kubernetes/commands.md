kubectl api-resources  (list resources)
kubectl explain {resource name} ( gets docs for a resource)

kubectl get cm kubeadm-config -n kube-system -o yaml (Checks what pod IP range the cluster was created with.)