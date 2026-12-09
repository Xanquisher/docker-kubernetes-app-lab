# Lesson 8: Kubernetes on-call drills

## Scenario
You are on call for the shop. Each drill below injects a realistic failure. Diagnose it from symptoms using the standard Kubernetes troubleshooting ladder, fix it, and write the root cause in one sentence.

## The ladder (always in this order)
1. `kubectl -n shop get pods -o wide` (status, restarts, node)
2. `kubectl -n shop describe pod <name>` (read **Events** at the bottom)
3. `kubectl -n shop logs <pod> [--previous]` (`--previous` = the crashed container's last words)
4. `kubectl -n shop get events --sort-by=.lastTimestamp | tail -20`
5. `kubectl -n shop exec -it <pod> -- sh` / `kubectl debug` for a closer look
6. `kubectl -n shop get endpoints <svc>` (empty = no Ready pods behind the Service)

## Drills (inject, diagnose, fix)
| # | Inject | Symptom | Where to look | Fix |
|---|---|---|---|---|
| 1 | `kubectl -n shop set image deploy/web web=shop-web:9.9.9` | `ImagePullBackOff` | describe pod -> Events | `rollout undo` |
| 2 | `kubectl -n shop set env deploy/api DB_HOST=wronghost` | pods `Running` but `0/1` | logs + `/ready` returns 503 | set `DB_HOST=db` |
| 3 | `kubectl -n shop set resources deploy/api --requests=memory=16Mi --limits=memory=16Mi` | `OOMKilled`, `CrashLoopBackOff` | describe pod -> Last State | `kubectl apply -f k8s/04-api.yaml` |
| 4 | `kubectl -n shop patch svc api -p '{"spec":{"selector":{"app":"apii"}}}'` | web shows 502/504, pods all healthy | `get endpoints api` is empty | restore selector |
| 5 | `kubectl -n shop patch ing shop --type=json -p='[{"op":"replace","path":"/spec/rules/0/host","value":"wrong.localtest.me"}]'` | 404 from the ingress | `describe ing`, curl with correct Host | restore host |
| 6 | `kubectl -n shop scale deploy/api --replicas=30` | many pods `Pending` | describe pod -> `Insufficient cpu/memory` | scale back; explain scheduling |
| 7 | `kubectl cordon shop-worker shop-worker2; kubectl -n shop rollout restart deploy/web` | new pods `Pending` | describe pod -> `unschedulable` | `uncordon` both |
| 8 | `kubectl -n shop delete pvc data-db-0` (PVC is protected while in use) then delete db-0 | db pod `Pending`/data gone | `get pvc`, `describe` | understand why data is lost; restore by redeploying (then `make verify`) |

Do drills one at a time and restore to a healthy state with `make verify` (16 checks) before the next.

## Check yourself
1. A pod is `Running` but `0/1 Ready`. What does that mean, and where do you look?
2. A Service exists, the pods are healthy, yet requests fail. What one command checks the link between them?
3. What does `CrashLoopBackOff` mean, and why does the delay between restarts grow?
4. What is the difference between `kubectl logs` and `kubectl logs --previous`?
5. Why are Pods `Pending` forever when the cluster has no free capacity?

## Your turn
Write drill 9 yourself (for example: break the Secret name in the Deployment, so pods stay in `CreateContainerConfigError`). Add it to this table with the symptom, the diagnosis steps and the fix.
