#!/usr/bin/env bash
# Install Prometheus + Grafana (kube-prometheus-stack) and wire up the shop API. Needs `make cluster-up` first.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/bin:$PATH"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update >/dev/null
helm upgrade --install kps prometheus-community/kube-prometheus-stack -n monitoring --create-namespace --version 94.5.0 \
  -f monitoring/kube-prometheus-values.yaml --wait --timeout 10m
kubectl apply -f monitoring/shop-servicemonitor.yaml -f monitoring/shop-dashboard.yaml
echo
echo "Grafana:    kubectl -n monitoring port-forward svc/kps-grafana 3000:80    then http://localhost:3000  (admin / lab-only-change-me)"
echo "Prometheus: kubectl -n monitoring port-forward svc/kps-kube-prometheus-stack-prometheus 9090:9090"
