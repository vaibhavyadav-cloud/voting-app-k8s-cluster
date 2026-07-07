#!/usr/bin/env bash
# Run on EVERY worker node.
# Replace the placeholder below with the real output from 02-init-master.sh
# (or regenerate on the master with: kubeadm token create --print-join-command)
set -euo pipefail

sudo kubeadm join <MASTER_PRIVATE_IP>:6443 \
  --token <TOKEN> \
  --discovery-token-ca-cert-hash sha256:<HASH>

echo "==> Worker joined. Verify from the master node with:"
echo "    kubectl get nodes"
