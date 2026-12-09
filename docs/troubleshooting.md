# Troubleshooting log

Real problems hit while building this project, and the fixes.

## API pod restarted once right after the first deploy
**Symptom:** `kubectl get pods` showed `RESTARTS 1` on both API pods.
**Cause:** at start-up the app waits for Postgres (`init_schema`). Gunicorn imports the app before serving, so `/health` did not answer for several seconds, and the liveness probe (initial delay 10 s) killed the container.
**Fix:** added a `startupProbe` on `/health` (up to 40 x 5 s) in `k8s/04-api.yaml`. Liveness only starts after it succeeds. Restarts are now 0.

## `helm install traefik` fails: "additional properties 'type' not allowed"
**Cause:** the Traefik chart changed its values schema; the Service type moved to `service.spec.type`.
**Fix:** use `--set service.spec.type=NodePort`, and pin every chart with `--version` so upgrades cannot break the lab unexpectedly.

## `kubectl apply -f k8s/` fails on kind-config.yaml
**Cause:** the kind config (`kind: Cluster`) is not a Kubernetes API object.
**Fix:** moved it to `cluster/`; the `k8s/` folder holds only real manifests.

## The HPA shows `<unknown>` for CPU right after install
**Cause:** metrics-server needs about a minute to collect its first samples.
**Fix:** `scripts/verify.sh` waits up to 2 minutes for the reading instead of failing immediately.

## WSL2 path quoting from Git Bash
When driving WSL from Git Bash, a path such as `/mnt/c/...` passed as a command-line argument is rewritten by Git Bash. Put the `cd /mnt/c/...` inside the `bash -c '...'` string instead.

## Rolling update still dropped requests (2 of 67)
**Cause:** Kubernetes removes a pod from the Service and sends it SIGTERM at the same time, so in-flight requests can reach a pod that is already stopping, even with `maxUnavailable: 0`.
**Fix:** `lifecycle.preStop: sleep 5` on the api and web containers. `scripts/selftest-drills.sh` measures this (0 failed requests expected).

## `kubectl set resources --limits=memory=16Mi` is rejected
A memory limit lower than the request (96Mi) is invalid. Lower `--requests` and `--limits` together.
