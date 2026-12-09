# Docker and Kubernetes App Lab

Take a small online shop made of four parts, pack each part into a container, run it on one computer with Docker Compose, then run it on a real multi-machine Kubernetes cluster that heals itself, scales up under load, updates without downtime and is watched by dashboards.

## Table of contents

1. [Overview](#1-overview)
2. [What you will learn](#2-what-you-will-learn)
3. [What you will build](#3-what-you-will-build)
4. [Prerequisites](#4-prerequisites)
5. [Quick start](#5-quick-start)
6. [The lessons](#6-the-lessons)
7. [How to know it works](#7-how-to-know-it-works)
8. [Project layout](#8-project-layout)
9. [Key terms in plain words](#9-key-terms-in-plain-words)
10. [Problems found while testing](#10-problems-found-while-testing)
11. [Limits of this project](#11-limits-of-this-project)
12. [Cleaning up](#12-cleaning-up)
13. [License](#13-license)

## 1. Overview

### The story
A team of developers has written a small shop. It has a web page, an API (the part that does the work), a database and a cache. Now it is your job, as the person who runs applications, to make it:

- **run the same way everywhere**, on your laptop, a test machine or a data center,
- **recover on its own** when a part crashes or a machine fails,
- **update without anyone noticing**, with no downtime,
- **grow automatically** when many customers show up at once,
- **be visible**, so you can see how healthy it is on a dashboard,
- **be tested automatically** every time someone changes the code.

### Containers and Kubernetes in one minute
- A **container** is a sealed box holding a program and everything it needs. A box that works on one computer works on any other computer.
- **Docker** builds and runs these boxes on one machine.
- **Kubernetes** is the manager of many boxes across many machines. You tell it what you want ("run two copies of this, keep them healthy") and it keeps making that true.

This project teaches both, in three stages: Docker Compose (one machine), Kubernetes (a cluster), then monitoring (Prometheus and Grafana).

### Everything runs on your own computer
The "cluster" is made with a tool called **kind**, which creates a three-machine Kubernetes cluster inside Docker. No cloud account and no cost.

## 2. What you will learn

- Packing a program into a container image, safely (not running as the administrator, with health checks)
- Running several containers together with Docker Compose, on separate private networks
- Creating a three-node Kubernetes cluster
- Deploying an app with Deployments, a StatefulSet for the database, Services and an Ingress
- Telling Kubernetes how to check that a container is healthy (startup, liveness and readiness checks)
- Setting memory and CPU limits
- Updating an app with zero downtime, and undoing a bad update
- Letting Kubernetes add and remove copies automatically (autoscaling)
- Keeping a minimum number of copies running during maintenance (PodDisruptionBudget)
- Watching the app with Prometheus and a Grafana dashboard
- Finding faults in a broken deployment

## 3. What you will build

```mermaid
flowchart LR
    U["Your browser<br/>shop.localtest.me:8081"] --> T["Traefik<br/>the front door (ingress)"]
    subgraph K["kind cluster: 1 control machine + 2 workers"]
      T --> W["web (nginx) x2<br/>the shop pages"]
      W -->|"/api/*"| A["api (Python Flask) x2 to x6<br/>grows under load"]
      A --> D[("db: Postgres<br/>keeps orders safe")]
      A --> R[("cache: Redis<br/>makes repeat questions fast")]
      P["Prometheus<br/>collects numbers"] -. "reads /metrics every 15 s" .-> A
      G["Grafana<br/>shows the dashboard"] --> P
    end
```

| Part | What it does |
|---|---|
| **web** | Shows the shop pages (nginx web server). |
| **api** | Does the work: creates and lists orders, reports its own health and numbers. |
| **db** | Postgres database. Stores the orders on a disk that survives restarts. |
| **cache** | Redis. Remembers answers so repeated questions are quick. |
| **Traefik** | The front door of the cluster. It sends visitors to the right place. |
| **Prometheus and Grafana** | Collect measurements and draw them as a dashboard. |

## 4. Prerequisites

### Your computer
- Linux, macOS, or Windows with **WSL2 and Ubuntu**.
- About **8 GB of free memory** and **10 GB of free disk space**.

### Software to install first
| Software | Why you need it |
|---|---|
| Docker Engine (Docker Desktop is not required) | Builds and runs containers |
| `kubectl` | The command that talks to Kubernetes |
| `kind` | Creates the practice cluster inside Docker |
| `helm` | Installs ready-made software (ingress, monitoring) into the cluster |
| Git | Downloads this project |

If you are on Linux with a 64-bit Intel or AMD processor, you can install the three Kubernetes tools without admin rights:

```bash
mkdir -p ~/bin && cd ~/bin
curl -fsSLo kubectl "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && chmod +x kubectl
curl -fsSLo kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64 && chmod +x kind
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | USE_SUDO=false HELM_INSTALL_DIR=$HOME/bin bash
```

### What you should already know
Basic terminal use. No Docker or Kubernetes experience is needed; the lessons start from zero.

### Tested on
Ubuntu 26.04 under WSL2 on Windows 11, with Docker Engine 29.10, kind 0.33, kubectl 1.37 and Helm 3.22. WSL2 was given 10 GB of memory.

## 5. Quick start

**Step 1. Download the project.**
```bash
git clone https://github.com/Xanquisher/docker-kubernetes-app-lab.git
cd docker-kubernetes-app-lab
```

**Stage 1. Run the shop with Docker Compose.** Open http://localhost:8080 afterwards.
```bash
make compose-up
make compose-down        # stop it when you are done
```

**Stage 2. Run the shop on Kubernetes.** The first time takes about 5 minutes. Open http://shop.localtest.me:8081 afterwards.
```bash
make cluster-up
make verify              # runs 16 checks
```

**Stage 3. Add monitoring.** Grafana opens on http://localhost:3000 (lesson 7 explains how).
```bash
make monitoring-up
bash scripts/verify-monitoring.sh
```

**Finish.**
```bash
make cluster-down
```

> **No `make` on your computer?** Each `make` shortcut is just one short command. Open the `Makefile`, copy the line under the shortcut you want and run it. Or install `make` (`sudo apt install make` on Ubuntu).

### Two ways to use this project
| If you want to... | Do this |
|---|---|
| **Learn** | Follow the [lessons](lessons/) in order. They use the same commands as the scripts, one at a time, with the reasons explained. |
| **See the finished result quickly** | Run the Quick start commands above. |

## 6. The lessons

| # | Lesson | What you do |
|---|---|---|
| 1 | Containers and images | Understand what a container is and how an image is made |
| 2 | Build the images | Package the API and the web page safely |
| 3 | Docker Compose | Run the whole shop on one machine, with private networks |
| 4 | Kubernetes cluster | Create the three-node cluster |
| 5 | Deploy the shop | Put every part into the cluster and open it through the front door |
| 6 | Scale and update | Grow under load, update with no downtime, undo a bad update |
| 7 | Monitoring | Install Prometheus and Grafana and read the dashboard |
| 8 | Break and fix | Run planted faults and find the cause of each |
| 9 | Clean up and next steps | Remove everything and see where to go next |

## 7. How to know it works

Measured on the test machine (WSL2, three-node kind cluster):

```
make verify                         16 passed, 0 failed
bash scripts/verify-monitoring.sh   5 passed, 0 failed
bash scripts/selftest-drills.sh     12 passed, 0 failed
```

What those checks prove, in plain words:

- **The 16 checks** show three machines ready, the database disk attached, the API and web running two copies each and spread over both workers, the page loading through the front door, an order created and read back through web, API and database, the cache answering the second request, the metrics page available, autoscaling reading CPU, the safety rule for maintenance in place, the API running as a limited user, and the data surviving the deletion of the database pod.
- **The 5 monitoring checks** show Prometheus running and collecting from the API, request numbers present, Grafana healthy and the "Shop API" dashboard loaded.
- **The 12 failure drills** show that:
  - during an update, 140 requests were sent and none failed,
  - undoing an update brings the old version back,
  - a bad image leaves the old pods serving while the new pod shows `ImagePullBackOff`,
  - when the database is down the API pods report "not ready" but are not restarted, the web page still loads and the data is intact afterwards,
  - a wrongly written Service leaves no destinations even though pods are healthy,
  - a 16 MiB memory limit gets the container killed for running out of memory (`OOMKilled`).

**Autoscaling.** With three busy loops of requests against `/api/stats`, the autoscaler grew the API from 2 copies to its maximum of 6.

**Automatic testing on GitHub.** The workflow in `.github/workflows/ci.yml` repeats the build, the manifest checks and the full cluster test on a clean GitHub machine on every change. Its first run (December 2026) passed both jobs: the image build and manifest check, then the 16-check test on a fresh three-node cluster in about 3 minutes.

## 8. Project layout

| Where | What is in it |
|---|---|
| `app/api`, `app/web` | The shop: a Flask API (`/health`, `/ready`, orders, stats, `/metrics`) and an nginx web page, each with a Dockerfile |
| `compose/` | The Docker Compose setup: two networks (the database cannot be reached from the web part), a saved volume, ordered start-up |
| `cluster/kind-config.yaml` | The three-node cluster definition |
| `k8s/` | The Kubernetes files: namespace, settings, Postgres, Redis, API, web, ingress |
| `monitoring/` | Prometheus and Grafana settings and the dashboard |
| `scripts/` | One script per stage, the lab password generator, the checks and the failure drills |
| `lessons/` | Nine lessons: idea, commands with reasons, break-and-fix, questions, "Your turn" |
| `.github/workflows/ci.yml` | The automatic test on every change |
| `docs/` | Troubleshooting log |

## 9. Key terms in plain words

| Term | What it means |
|---|---|
| **Container** | A sealed box with a program and everything it needs. |
| **Image** | The recipe-made template a container starts from. |
| **Docker Compose** | Runs several containers together on one machine from one file. |
| **Kubernetes** | The manager that runs containers across many machines and keeps them healthy. |
| **Cluster** | A group of machines managed together. |
| **Node** | One machine in the cluster. |
| **Pod** | The smallest unit Kubernetes runs, usually one container. |
| **Deployment** | Tells Kubernetes "keep this many copies of this running". |
| **StatefulSet** | Like a Deployment, but for programs that keep data, such as a database. |
| **Service** | A steady name and address in front of changing pods. |
| **Ingress** | The front door that sends outside visitors to the right Service. |
| **Probe** | A health check. Kubernetes uses three: startup (has it started?), liveness (is it alive?) and readiness (can it take visitors?). |
| **HPA (autoscaler)** | Adds or removes copies automatically depending on how busy they are. |
| **PodDisruptionBudget** | A rule that keeps a minimum number of copies up during maintenance. |
| **Rolling update** | Replacing old copies with new ones a few at a time, so there is no downtime. |
| **Helm** | A package manager for Kubernetes software. |
| **Prometheus** | Collects measurements from running programs. |
| **Grafana** | Draws those measurements as dashboards. |
| **CI** | Automatic testing every time the code changes. |

## 10. Problems found while testing

These real problems came up while the project was built. More detail is in [docs/troubleshooting.md](docs/troubleshooting.md).

- **The API restarted at first deploy.** It waits for the database when it starts, and the liveness check killed it before it was ready. The fix was a startup probe, the standard answer for slow starters.
- **A Helm chart broke the build.** An unpinned chart changed a setting name between versions. The fix was pinning every chart to the version that was tested.
- **`kubectl apply -f k8s/` tried to apply the cluster file.** The kind config is not a Kubernetes object. The fix was keeping it in its own `cluster/` folder.
- **Updates dropped some requests.** Even with no pods allowed to be unavailable, Kubernetes removes a pod from the front door and tells it to stop at the same moment. Adding a 5-second wait before shutdown fixed it. Three updates in a row then served 397 requests with no failures.
- **Same names everywhere.** The parts are called `api`, `db` and `cache` in both Compose and Kubernetes, so the same web server settings work in both.

## 11. Limits of this project

- **No network rules enforced.** kind's default network ignores NetworkPolicy. A real cluster needs Calico or Cilium.
- **Lab passwords are generated on your machine.** `scripts/lab-secrets.sh` creates random ones in a git-ignored file. Real systems use a secrets manager.
- **No image registry, signing or vulnerability scanning.** Images are loaded straight into the cluster.
- **One control machine and one database pod.** Those two parts are not highly available.
- **No GitOps, service mesh or cloud load balancer.** Cloud networking is covered separately in the AWS project.
- The passwords are random and stay on your machine (`.lab-secrets.env` and `compose/.env`, never committed). Still, never reuse a lab password anywhere real.

## 12. Cleaning up

| Goal | Command |
|---|---|
| Stop the Compose version | `make compose-down` |
| Delete the Kubernetes cluster and everything in it | `make cluster-down` |

## 13. License

MIT. See [LICENSE](LICENSE).
