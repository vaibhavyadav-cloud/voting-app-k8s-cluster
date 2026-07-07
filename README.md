# Voting App on a Self-Managed K8s Cluster (kubeadm on EC2)

Why I built this: I wanted to actually understand what EKS hides from you. Most people (including
me, before this) only know `eksctl create cluster` — you never see the control plane come up, you
never deal with node join tokens, you never have to fix your own CNI. So I spun up 3 plain EC2
instances in ap-south-1 and built a cluster from scratch with kubeadm, then deployed the classic
Docker "voting app" (vote/redis/worker/db/result) on top of it to make sure it actually worked
end-to-end, not just `kubectl get nodes` looking green.

Took me a couple of evenings, mostly because of two networking issues I didn't expect going in
(details in `troubleshooting.md` — the security group one especially cost me almost 2 hours).

## Setup

![architecture](./docs/architecture-diagram.svg)

3x EC2 instances, ap-south-1, all in the same VPC/subnet for simplicity:
- 1x master — t3.medium (control plane needs a bit more headroom than I expected)
- 2x workers — t3.medium

Ubuntu 22.04 on all three. Not using EKS, not using kops — just kubeadm, by hand.

## What's actually in this repo

```
cluster-setup/     # the scripts I ran on each node, in order
k8s-manifests/      # the voting app itself
troubleshooting.md  # stuff that broke and how I fixed it
```

## How I actually did this (commands, roughly in order)

**On all 3 nodes first:**
```bash
scp cluster-setup/01-prerequisites.sh ubuntu@<node-ip>:~/
ssh ubuntu@<node-ip>
chmod +x 01-prerequisites.sh
./01-prerequisites.sh
```
This installs containerd + kubeadm/kubelet/kubectl and does the sysctl/swap stuff kubelet needs.
Ran this on master and both workers, one SSH session at a time (didn't bother scripting parallel
SSH, only 3 boxes).

**Then on the master only:**
```bash
./cluster-setup/02-init-master.sh
```
This prints a `kubeadm join ...` command at the end with a token + hash — **copy this
immediately**, I lost it once and had to regenerate with:
```bash
kubeadm token create --print-join-command
```

**On each worker**, paste the real join command (not the placeholder in `03-join-worker.sh` —
that file is just a template so you remember the shape of the command):
```bash
sudo kubeadm join 10.0.x.x:6443 --token abcdef.0123456789abcdef \
  --discovery-token-ca-cert-hash sha256:<long hash>
```

**Back on master**, once `kubectl get nodes` shows all 3 (even if NotReady):
```bash
./cluster-setup/04-cni-install.sh
```
Installs Calico. Nodes flip to `Ready` once this is in — they will NOT go Ready before this,
which confused me for a bit the first time (see troubleshooting notes).

**Deploying the app:**
```bash
kubectl apply -f k8s-manifests/00-namespace.yaml
kubectl apply -f k8s-manifests/
kubectl get pods -n voting-app -w
```

Then hit `http://<any-node-public-ip>:30080` for the vote UI and `:30081` for results.
(Had to go add an inbound rule for those two ports in the EC2 security group — they're not open
by default obviously.)

## Why Calico and not Flannel

Mostly wanted to try Calico since I'd already used Flannel on a previous cluster. BGP-based
routing, and it gives you NetworkPolicy support if I ever want to lock down which pods can talk
to which — Flannel doesn't do that out of the box.

## A couple of design choices worth mentioning

- `db` (postgres) deployment uses `strategy: Recreate` instead of the default rolling update.
  Learned this the hard way — with a single ReadWriteOnce PVC, a rolling update tries to bring up
  the new pod before killing the old one, and you get two postgres processes fighting over the
  same data directory. Recreate kills the old pod first.
- Resource requests/limits are set on every container. With only 3 nodes and no autoscaling, it's
  easy for one greedy pod (worker was the culprit for me) to eat all the CPU on a node and starve
  everything else on it.

## What I'd do differently next time

- Set up etcd snapshots — right now if the master dies, cluster state is gone. Fine for a demo,
  not fine for anything real.
- Multi-master (stacked etcd) for actual HA — this is single control-plane, single point of
  failure.
- Probably use `kubeadm init --upload-certs` and a proper join script instead of manually copying
  tokens around if I ever add more nodes later.

See [`troubleshooting.md`](./troubleshooting.md) for the actual problems I hit while doing this.
