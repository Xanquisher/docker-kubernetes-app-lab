# Lesson 5: Deploy the platform the production way

## Scenario
Move the shop from Compose to the cluster, with the settings a real team insists on: configuration separate from images, secrets separate from config, a persistent disk for the database, health probes, resource limits, and no downtime updates.

## Concept (map each to a manifest)
| Idea | Where | Why |
|---|---|---|
| **Deployment** | `k8s/04-api.yaml`, `05-web.yaml` | Keeps N identical pods running; handles rolling updates |
| **StatefulSet + PVC** | `k8s/02-postgres.yaml` | Stable identity (`db-0`) and a disk that follows it |
| **Service** | each file | A stable name and IP in front of changing pods; this is why the nginx config can still say `http://api:8000` |
| **ConfigMap / Secret** | `k8s/01-config.yaml` (settings), `scripts/cluster-up.sh` (creates the Secret) | Settings and credentials injected as environment variables, not baked into the image |
| **Startup probe** | api | Gives a slow-starting app time to boot before liveness checks begin (the API waits for the database; without this it was killed and restarted once at first deploy, which is how I found out) |
| **Liveness probe** | api, web, db | Restart a pod that is stuck |
| **Readiness probe** | api, web, db | Send traffic only to pods that can serve it (the API checks the database and Redis) |
| **requests / limits** | all | `requests` = what the scheduler reserves; `limits` = the ceiling (CPU is throttled, memory overrun is OOM-killed) |
| **RollingUpdate** `maxUnavailable: 0` | api, web | New pod must be Ready before an old one stops: zero downtime |
| **PodDisruptionBudget** | api | A node drain may never remove the last API pod |
| **HPA** | api | Adds pods automatically when CPU goes over 50% |
| **securityContext** | api | Non-root, no privilege escalation, no Linux capabilities |
| **Ingress** | `k8s/06-ingress.yaml` | Host-based HTTP routing from outside |

## Do it
```bash
kubectl -n shop get all                              # everything in the namespace
kubectl -n shop get pods -o wide                     # which node runs which pod
kubectl -n shop describe deploy api                  # read Events at the bottom; the first place to look when something is off
kubectl -n shop get cm,secret                        # config objects
kubectl -n shop get secret shop-secrets -o jsonpath='{.data.DB_PASSWORD}' | base64 -d; echo   # secrets are only base64, NOT encrypted
kubectl -n shop get pvc,pv                           # the database's disk
kubectl -n shop logs deploy/api --tail=20            # app logs
kubectl -n shop exec -it db-0 -- psql -U shop -d shop -c 'select count(*) from orders;'
curl -s -H 'Host: shop.localtest.me' http://localhost:8081/api/version     # which pod answered
for i in 1 2 3 4 5 6; do curl -s -H 'Host: shop.localtest.me' http://localhost:8081/api/version; echo; done   # pod name changes: load balancing
make verify                                          # 16 automated checks
```
Browse http://shop.localtest.me:8081 and place orders. Run the `version` loop and note the pod names alternate.

Reach services without the ingress: `kubectl -n shop port-forward svc/api 8000:8000` then `curl localhost:8000/ready`.

## Break it / fix it
1. **Readiness failure:** `kubectl -n shop scale sts db --replicas=0`. Within seconds `kubectl -n shop get pods` shows API pods `0/1` (not ready) but **not restarted**, and web requests to `/api/orders` fail while the page itself still loads. That is the point of separate liveness and readiness probes. Restore with `--replicas=1`; the API pods become Ready again, data intact.
2. **Bad image:** `kubectl -n shop set image deploy/api api=shop-api:does-not-exist`. See `ErrImagePull` / `ImagePullBackOff` in `kubectl get pods`, read `describe pod`, and notice the old pods keep serving (rolling update protects you). Undo: `kubectl -n shop rollout undo deploy/api`.
3. **Wrong secret:** edit `DB_PASSWORD` in the Secret to something else and `kubectl -n shop rollout restart deploy/api`. The new pods never become Ready (`/ready` returns 503). `kubectl -n shop logs` shows the authentication error. Fix the value and restart.
4. **OOM kill:** `kubectl -n shop set resources deploy/api --requests=memory=16Mi --limits=memory=16Mi` (a limit below the request is rejected, so lower both), watch `kubectl -n shop get pods -w` for `OOMKilled` / `CrashLoopBackOff`, and use `kubectl -n shop describe pod` to see `Last State: Terminated, Reason: OOMKilled`. Restore with `kubectl apply -f k8s/04-api.yaml`.

## Check yourself
1. What is the difference between a liveness and a readiness probe? What happens when each fails?
2. Why is a database a StatefulSet and not a Deployment?
3. Why are Kubernetes Secrets not truly secret, and what do companies do about it?
4. What does `maxUnavailable: 0` guarantee during an update?
5. What happens to a container that exceeds its CPU limit? Its memory limit?

## Your turn
Add a `CronJob` that runs every minute and prints the order count using `psql` (image `postgres:16-alpine`, same env from the ConfigMap and Secret). Verify it with `kubectl -n shop get jobs` and `kubectl -n shop logs job/<name>`.
