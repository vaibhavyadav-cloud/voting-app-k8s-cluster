#!/usr/bin/env bash
# Run ONLY on the master node, AFTER all workers have joined
set -euo pipefail

echo "==> Installing Calico CNI (pod-to-pod networking across nodes)"
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.0/manifests/calico.yaml

echo "==> Waiting for all nodes to reach Ready state"
kubectl wait --for=condition=Ready nodes --all --timeout=180s

echo "==> Cluster nodes:"
kubectl get nodes -o wide

echo "==> System pods:"
kubectl get pods -n kube-system
