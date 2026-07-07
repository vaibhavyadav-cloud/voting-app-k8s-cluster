# Troubleshooting Notes

Just the stuff that actually broke while I was doing this, roughly in the order I hit them.

---

### 1. Nodes stuck in `NotReady` after `kubeadm join`

First time I did this I ran `kubectl get nodes` right after joining all 3 workers and got:

```
NAME       STATUS     ROLES           AGE   VERSION
master     NotReady   control-plane   4m    v1.29.0
worker-1   NotReady   <none>          2m    v1.29.0
worker-2   NotReady   <none>          1m    v1.29.0
```

Panicked a bit, thought I'd messed up the join command. Turns out — no CNI installed yet, and
kubelet just won't mark a node Ready without pod networking. Ran:

```bash
kubectl get pods -n kube-system
```
and saw coredns pods stuck in `Pending`. That was the clue. Applied Calico and within like 30
seconds all 3 nodes went Ready. Should've read the kubeadm docs more carefully before panicking.

### 2. Worker join command "expired"

Came back to this the next day to add a node and the join command from day 1 obviously didn't
work anymore — tokens expire after 24h by default. Command for next time:

```bash
kubeadm token create --print-join-command
```

### 3. This one took forever — pods on different nodes couldn't talk to each other

Vote pod was on worker-1, redis was on worker-2. Vote UI loaded fine but voting just hung/errored.
Checked pod logs, checked the app itself, checked Calico pods (all Running) — spent a long time
looking in the wrong place before I remembered: AWS security groups. I'd only opened the app
ports (30080/30081) in the SG, nothing for node-to-node cluster traffic.

Kubernetes/Calico need these open between nodes (not from the internet, just node-to-node within
the same SG):
- 6443 (API server)
- 2379-2380 (etcd)
- 10250-10252 (kubelet/scheduler/controller-manager)
- 179 (BGP, since I'm using Calico — would be different for Flannel, UDP 8472)

Once I added a rule allowing all traffic between instances in the same SG (lazy but it's a demo
cluster), pods could actually reach each other across nodes. This is the one that should be in an
interview answer if anyone asks about a networking bug I've debugged.

### 4. Postgres pod kept restarting / worker lost connection

Redeployed the `db` manifest with a small change (bumped resource limits) and postgres started
crash-looping. `kubectl describe pod` showed it was fighting for a lock on the data directory —
two postgres processes briefly running against the same PVC because the deployment was doing a
rolling update by default. Switched `db-deployment.yaml` to:

```yaml
strategy:
  type: Recreate
```

so the old pod fully terminates before the new one starts. Obvious in hindsight, wasn't at the time.

### 5. Couldn't reach the app from my laptop

Small one — NodePort services need the port opened in the SG for external access too, not just
internal cluster traffic. Added 30080 and 30081 for my IP (not 0.0.0.0/0, this is just for me
testing) and it worked.
