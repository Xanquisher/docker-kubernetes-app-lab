# Lesson 6: Scaling, rolling updates and rollbacks

## Scenario
Black Friday: traffic jumps. Then a new version of the API must be released without taking the shop down, and one release turns out to be bad and must be rolled back in seconds.

## Concept
- **Manual scaling** changes `replicas`. **Autoscaling (HPA)** watches CPU and changes it for you, within `minReplicas`..`maxReplicas`.
- **Rolling update:** replace pods gradually. With `maxSurge: 1, maxUnavailable: 0` there is always a full set of Ready pods.
- **Rollout history:** Kubernetes keeps old ReplicaSets so `rollout undo` is instant.
- **Versioning:** immutable image tags (`1.0.0`, `1.1.0`), never `latest`, so you always know what runs.

## Do it
```bash
# 1. manual scaling
kubectl -n shop scale deploy/api --replicas=4
kubectl -n shop get pods -l app=api -o wide          # spread over the workers
kubectl -n shop scale deploy/api --replicas=2

# 2. release version 1.1.0 with zero downtime
sed -i 's/APP_VERSION", "1.0.0"/APP_VERSION", "1.1.0"/' app/api/app.py      # (or just rebuild; APP_VERSION also comes from the env)
docker build -q -t shop-api:1.1.0 app/api && kind load docker-image shop-api:1.1.0 --name shop
# in a second terminal, hit the site continuously and watch for any error:
while true; do curl -s -o /dev/null -w '%{http_code} ' -H 'Host: shop.localtest.me' http://localhost:8081/api/version; sleep 0.3; done
kubectl -n shop set image deploy/api api=shop-api:1.1.0
kubectl -n shop set env deploy/api APP_VERSION=1.1.0
kubectl -n shop rollout status deploy/api
curl -s -H 'Host: shop.localtest.me' http://localhost:8081/api/version        # now version 1.1.0
# the continuous loop printed only 200s: no downtime

# 3. roll back
kubectl -n shop rollout history deploy/api
kubectl -n shop rollout undo deploy/api
kubectl -n shop rollout status deploy/api

# 4. autoscaling under load
kubectl -n shop get hpa api -w                       # leave running in terminal A
# terminal B: generate load from inside the cluster
kubectl -n shop run load --rm -it --image=busybox:1.36 --restart=Never -- sh -c 'while true; do wget -q -O- http://api:8000/api/stats >/dev/null; done'
# terminal A: after ~1-2 minutes TARGETS rises above 50% and REPLICAS grows; stop the load (Ctrl+C) and it scales back after ~5 min
```

## Break it / fix it
1. **Release a broken version:** `kubectl -n shop set image deploy/api api=shop-api:does-not-exist` while the `while true` loop runs. The loop still prints only 200s because old pods keep serving; the new pod sits in `ImagePullBackOff`. This is rolling updates protecting you. `rollout undo`.
2. **Readiness that never passes:** patch the readiness path to `/nope` (`kubectl -n shop patch deploy api --type=json -p='[{"op":"replace","path":"/spec/template/spec/containers/0/readinessProbe/httpGet/path","value":"/nope"}]'`). The rollout stalls with the old pods still serving. `kubectl -n shop rollout status` waits; undo it.
3. **PDB in action:** `kubectl drain shop-worker --ignore-daemonsets --delete-emptydir-data` evicts pods one at a time and respects `minAvailable: 1`. Put the node back with `kubectl uncordon shop-worker`.

> **Why the manifests have a `preStop` sleep:** in testing, a rolling update with `maxUnavailable: 0` still dropped 2 of 67 requests. Kubernetes tells the load balancer to stop sending traffic and sends SIGTERM to the old pod at the *same moment*, so a few requests can land on a pod that is already shutting down. A 5-second `preStop` sleep in the API and web containers closes that gap. Remove it from `k8s/04-api.yaml`, repeat the continuous-curl update and see the errors return.

## Check yourself
1. Why use immutable version tags instead of `latest`?
2. What does `kubectl rollout undo` actually do?
3. What does the HPA need in order to work (hint: metrics-server) and what does "50%" refer to?
4. Why did the continuous `curl` show no errors during the update?
5. What does a PodDisruptionBudget protect against?

## Your turn
Change the HPA `averageUtilization` to 30, apply it, run the load generator, and record how many replicas the API needed and how long scaling took.
