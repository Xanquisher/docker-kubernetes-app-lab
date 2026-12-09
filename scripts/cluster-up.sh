#!/usr/bin/env bash
# Create the kind cluster, install ingress (Traefik) and metrics-server, load the images, deploy the shop.
# Run from the repo root on Linux/macOS/WSL2 with docker, kind, kubectl and helm on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/bin:$PATH"

echo "== 1. build images"
docker build -q -t shop-api:1.0.0 app/api
docker build -q -t shop-web:1.0.0 app/web

echo "== 2. create the cluster (1 control plane + 2 workers)"
kind get clusters | grep -qx shop || kind create cluster --config cluster/kind-config.yaml
kubectl config use-context kind-shop >/dev/null

echo "== 3. load the images into every node (no registry needed)"
kind load docker-image shop-api:1.0.0 shop-web:1.0.0 --name shop

echo "== 4. ingress controller (Traefik) and metrics-server"
helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1 || true
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null 2>&1 || true
helm repo update >/dev/null
helm upgrade --install traefik traefik/traefik -n traefik --create-namespace --version 43.1.0 \
  --set service.spec.type=NodePort --set ports.web.nodePort=30080 --set ports.websecure.nodePort=30443 \
  --set ingressClass.enabled=true --set ingressClass.isDefaultClass=true --wait --timeout 5m
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system --version 3.14.0 \
  --set 'args={--kubelet-insecure-tls}' --wait --timeout 5m    # insecure-tls: kind kubelets use self-signed certs (lab only)

echo "== 5. deploy the shop"
source scripts/lab-secrets.sh        # random lab passwords, kept in .lab-secrets.env (git-ignored)
kubectl apply -f k8s/00-namespace.yaml
printf 'DB_PASSWORD=%s\nPOSTGRES_PASSWORD=%s\n' "$DB_PASSWORD" "$DB_PASSWORD" \
  | kubectl -n shop create secret generic shop-secrets --from-env-file=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f k8s/
kubectl -n shop rollout status statefulset/db --timeout=180s
kubectl -n shop rollout status deploy/cache deploy/api deploy/web --timeout=180s 2>/dev/null || {
  for d in cache api web; do kubectl -n shop rollout status deploy/$d --timeout=180s; done; }
echo
kubectl -n shop get pods -o wide
echo; echo "Open http://shop.localtest.me:8081  (or: curl -H 'Host: shop.localtest.me' http://localhost:8081/healthz)"
