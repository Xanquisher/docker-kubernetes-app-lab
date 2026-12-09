# Lesson 4: A real Kubernetes cluster on your machine

## Scenario
One machine running Compose does not survive a server failure, cannot scale by itself, and cannot update without downtime. Companies use Kubernetes. You build a 3-node cluster (1 control plane, 2 workers) with **kind** ("Kubernetes in Docker": each node is a container), install an **ingress controller** (Traefik) so web traffic enters the cluster, and **metrics-server** so Kubernetes can see CPU use.

## Concept
- **Control plane:** the API server (everything talks to it, including `kubectl`), etcd (the database of cluster state), the scheduler (chooses a node for each pod), controller manager (keeps reality equal to what you declared).
- **Worker nodes:** run **kubelet** (starts pods), a container runtime (containerd), and kube-proxy (service networking).
- **Declarative model:** you write YAML describing the *desired state*; controllers constantly work to make the world match. Delete a pod and it comes back because the desired state still says "2 replicas".
- **Namespace:** a folder inside the cluster; the shop lives in `shop`.
- **Ingress controller:** an ordinary pod (Traefik) that receives HTTP from outside and routes by host/path to services.

## Do it
Prerequisites in WSL2/Linux: Docker, `kind`, `kubectl`, `helm` (see the main README). Then:
```bash
make cluster-up           # builds the images, creates the cluster, installs Traefik + metrics-server, deploys the shop (~5 min)
kubectl cluster-info
kubectl get nodes -o wide                          # 3 nodes, all Ready
kubectl get pods -A                                # every pod in the cluster, including system ones
kubectl -n kube-system get pods                    # the control-plane parts, as pods
kubectl config get-contexts                        # kubectl can talk to several clusters; the * is the current one
docker ps --format '{{.Names}}'                    # the "nodes" are just three Docker containers: shop-control-plane, shop-worker, shop-worker2
kubectl describe node shop-worker | head -40       # capacity, allocated resources, pods on this node
```
Read `scripts/cluster-up.sh` and `cluster/kind-config.yaml`. Every step is commented.

## Break it / fix it
1. **Kill a node:** `docker stop shop-worker2`, then `kubectl get nodes` (after about 40 s it is `NotReady`) and `kubectl -n shop get pods -o wide`. Pods on that node are marked, and after the eviction timeout (5 min by default) rescheduled. Bring it back: `docker start shop-worker2`.
2. **Delete a pod:** `kubectl -n shop delete pod -l app=web` and immediately `kubectl -n shop get pods -w`: a replacement appears at once. That is the desired-state loop at work.
3. **Wrong context:** `kubectl config use-context kind-shop` is how you make sure you are not about to run a command against the wrong cluster. Practise reading `kubectl config current-context` before any `delete`.

## Check yourself
1. What stores the cluster's state, and what talks to it?
2. What does the scheduler decide?
3. Why does a deleted pod from a Deployment come back?
4. What is an ingress controller, and why is it needed in addition to a Service?
5. How can three "nodes" run on one laptop?

## Your turn
Use `kubectl explain pod.spec.containers.resources` and `kubectl api-resources | head -30` to find five resource types you have not used yet, and write one sentence on each in `docs/learning-log.md`.
