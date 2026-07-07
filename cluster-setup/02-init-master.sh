#!/usr/bin/env bash
# Run ONLY on the master node
set -euo pipefail

# Use the EC2 private IP so pods/nodes communicate over the VPC, not public internet
MASTER_PRIVATE_IP=$(curl -s http://169.254.169.254/latest/meta-data/local-ipv4)
POD_CIDR="192.168.0.0/16"   # matches Calico's default expected range

echo "==> Initializing control plane on ${MASTER_PRIVATE_IP}"
sudo kubeadm init \
  --apiserver-advertise-address="${MASTER_PRIVATE_IP}" \
  --pod-network-cidr="${POD_CIDR}"

echo "==> Configuring kubectl for the current user"
mkdir -p "$HOME/.kube"
sudo cp -i /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"

echo "==> Save the 'kubeadm join ...' command printed above."
echo "    It's needed on every worker node in 03-join-worker.sh"
echo "    If lost, regenerate with: kubeadm token create --print-join-command"
