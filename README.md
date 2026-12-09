# Docker and Kubernetes App Lab

A small online-shop platform (web front end, Python API, Postgres database, Redis cache) that you containerise, run with Docker Compose, then deploy on a real multi-node Kubernetes cluster with ingress, autoscaling, rolling updates, Prometheus and Grafana monitoring, and a CI pipeline that tests the whole thing on every push. Nine lessons teach it step by step, with real failure drills.

```mermaid
flowchart LR
    U["Browser / curl<br/>shop.localtest.me:8081"] --> T["Traefik ingress"]
    subgraph K["kind cluster: 1 control plane + 2 workers"]
      T --> W["web (nginx) x2"]
      W -->|"/api/*"| A["api (Flask + gunicorn) x2-6<br/>HPA, PDB, probes"]
      A --> D[("db: Postgres<br/>StatefulSet + PVC")]
      A --> R[("cache: Redis")]
      P["Prometheus"] -. "scrape /metrics every 15 s" .-> A
      G["Grafana dashboard"] --> P
    end
```

## Problem / scenario
Developers hand operations a multi-service application. It has to run identically everywhere, survive crashes and node failures, update without downtime, scale under load, be observable, and be tested automatically. This project does exactly that, in three stages: **Docker Compose** (one machine), **Kubernetes** (a cluster), **monitoring** (Prometheus + Grafana).

## What this project contains
| Part | Where | What it shows |
|---|---|---|
| The application | `app/api`, `app/web` | Flask API with `/health`, `/ready`, Postgres, Redis cache, Prometheus metrics; nginx front end |
| Dockerfiles | `app/*/Dockerfile` | Non-root, pinned dependencies, layer caching, health checks, production server |
| Compose stack | `compose/` | Service discovery, two networks (db is not reachable from web), named volume, health-gated start order |
| Cluster | `cluster/kind-config.yaml` | 3-node Kubernetes cluster inside Docker (kind) |
| Manifests | `k8s/` | Deployments, StatefulSet + PVC, Services, ConfigMap/Secret, startup/liveness/readiness probes, requests/limits, rolling update with zero downtime, PodDisruptionBudget, HPA, non-root security context, Ingress |
| Monitoring | `monitoring/` | kube-prometheus-stack, ServiceMonitor, auto-loaded Grafana dashboard |
| Automation | `scripts/`, `Makefile` | One command per stage; `verify.sh` runs 16 end-to-end checks |
| CI | `.github/workflows/ci.yml` | Builds images, schema-validates manifests, creates a fresh cluster and runs all checks on every push |
| Lessons | `lessons/01..09` | Concept, commands with reasons, break-and-fix, questions, "Your turn" tasks |

## How to reproduce
Prerequisites (Linux, macOS, or Windows with WSL2 + Ubuntu): **Docker Engine** (not required to be Docker Desktop), `kubectl`, `kind`, `helm`; about 8 GB free RAM and 10 GB disk. Tested on Ubuntu 26.04 under WSL2 on Windows 11 with Docker Engine 29.10, kind 0.33, kubectl 1.37, Helm 3.22 and 10 GB given to WSL2.

```bash
git clone https://github.com/Xanquisher/docker-kubernetes-app-lab.git
cd docker-kubernetes-app-lab

# Stage 1: Docker Compose  ->  http://localhost:8080
make compose-up
make compose-down

# Stage 2: Kubernetes  ->  http://shop.localtest.me:8081   (about 5 minutes the first time)
make cluster-up
make verify

# Stage 3: monitoring  ->  Grafana on http://localhost:3000 (see lesson 7)
make monitoring-up
bash scripts/verify-monitoring.sh

make cluster-down                  # when finished
```
Install the tools in `~/bin` without sudo, if you need them (Linux x86-64):
```bash
mkdir -p ~/bin && cd ~/bin
curl -fsSLo kubectl "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && chmod +x kubectl
curl -fsSLo kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64 && chmod +x kind
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | USE_SUDO=false HELM_INSTALL_DIR=$HOME/bin bash
```

> **No `make` installed?** Each `make` target is one short command. Open the `Makefile`, copy the line under the target you want, and run it. Install `make` with `sudo apt install make` (Ubuntu) if you prefer.

To learn: follow [lessons/](lessons/) in order. They use the same commands the scripts run, one at a time, and explain each one.

## Results / verification
Measured on the test machine (WSL2, 3-node kind cluster):

```
make verify                         16 passed, 0 failed
  3 Ready nodes, db StatefulSet and PVC bound, api x2 and web x2 ready, pods spread over both workers,
  page served through ingress, order created web -> api -> Postgres and read back, Redis cache hit on the
  second stats call, /metrics exposed, HPA reading CPU, PodDisruptionBudget present, api runs as non-root,
  data survives deleting the database pod

bash scripts/verify-monitoring.sh   5 passed, 0 failed
  Prometheus ready, scraping the API pods, request metrics present, Grafana healthy, "Shop API" dashboard loaded

bash scripts/selftest-drills.sh     12 passed, 0 failed
  rolling update: 140 requests during the update, none failed
  rollout undo restores the previous version
  bad image: old pods keep serving, new pod shows ImagePullBackOff
  database down: API pods go 0/1 (not ready) but are NOT restarted, web page still loads, data intact afterwards
  wrong Service selector: endpoints empty while pods are healthy
  16Mi memory limit: container OOMKilled
```

Autoscaling: with three busy loops of requests against `/api/stats`, the HPA scaled the API from 2 pods to its maximum of 6.

The CI workflow (`.github/workflows/ci.yml`) repeats the build, manifest validation and the full cluster test on a clean GitHub runner on every push. Its first run on GitHub (Dec 2026) passed both jobs: image build and manifest validation, then the full 16-check verify on a fresh 3-node cluster in about 3 minutes.

## What I learned
Real problems found while building and testing (details in [docs/troubleshooting.md](docs/troubleshooting.md)):
- The API crashed once at first deployment because it waits for the database at start-up and the liveness probe killed it first. Fix: a `startupProbe`, the standard pattern for slow starters.
- An unpinned Helm chart broke the build when its values schema changed (`service.type` moved to `service.spec.type`). Fix: every chart is pinned to the tested version.
- `kubectl apply -f k8s/` tried to apply the kind config file as a Kubernetes object. Fix: keep non-Kubernetes files out of the manifest folder.
- A rolling update with `maxUnavailable: 0` still dropped requests until a `preStop` sleep was added: Kubernetes removes a pod from the load balancer and sends SIGTERM at the same moment. After the fix, 3 consecutive updates served 397 requests with no failures.
- Services are reached by the same names (`api`, `db`, `cache`) in Compose and in Kubernetes, so the same nginx config works in both.

## Not covered / honest limits
- NetworkPolicy is not enforced (kind's default network plugin ignores it); production needs Calico or Cilium.
- Secrets are committed lab values; real systems use Vault, External Secrets or Sealed Secrets.
- Images are loaded straight into the cluster; there is no registry, image signing or vulnerability scanning.
- One control-plane node and one Postgres pod, so no high availability for those two.
- No GitOps (Argo CD), service mesh or cloud load balancer. The AWS project in this series deploys this app to the cloud.
- All passwords in this repo are lab-only and must never be reused.

## License
MIT. See [LICENSE](LICENSE).
