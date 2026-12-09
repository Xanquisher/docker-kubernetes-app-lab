#!/usr/bin/env bash
# Checks that Prometheus scrapes the API and Grafana loaded the dashboard. Run after `make monitoring-up`.
export PATH="$HOME/bin:$PATH"
source "$(dirname "$0")/lab-secrets.sh"    # loads GRAFANA_ADMIN_PASSWORD from the git-ignored .lab-secrets.env
pass=0; fail=0
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
PROM="/api/v1/namespaces/monitoring/services/kps-kube-prometheus-stack-prometheus:9090/proxy/api/v1"
GRAF="/api/v1/namespaces/monitoring/services/kps-grafana:80/proxy/api"
check "Prometheus is ready"                      bash -c "kubectl get --raw '$PROM/status/runtimeinfo' | grep -q success"
# generate some traffic so the counters move
for i in 1 2 3 4 5; do curl -s -H 'Host: shop.localtest.me' http://localhost:8081/api/orders >/dev/null; done
# wait (up to 2 min) until Prometheus has scraped the shop API at least once
UPQ="$PROM/query?query=up%7Bnamespace%3D%22shop%22%2Cservice%3D%22api%22%7D"
for i in $(seq 1 24); do kubectl get --raw "$UPQ" 2>/dev/null | grep -q '"1"' && break; sleep 5; done
check "Prometheus scrapes the shop API pods (up==1)" bash -c "kubectl get --raw '$PROM/query?query=up%7Bnamespace%3D%22shop%22%2Cservice%3D%22api%22%7D' | grep -q '\"1\"\]'"
check "API request metric has data"              bash -c "kubectl get --raw '$PROM/query?query=shop_api_requests_total' | grep -q list_orders"
# Grafana needs a login, so use a short-lived port-forward with the lab credentials
kubectl -n monitoring port-forward svc/kps-grafana 3999:80 >/dev/null 2>&1 &
PF=$!; sleep 4
check "Grafana is healthy"                       bash -c "curl -sf http://localhost:3999/api/health | grep -q ok"
check "Grafana loaded the Shop API dashboard"    bash -c "curl -sf -u \"admin:\$GRAFANA_ADMIN_PASSWORD\" 'http://localhost:3999/api/search?query=Shop' | grep -q 'Shop API'"
kill $PF 2>/dev/null
echo; echo "Result: $pass passed, $fail failed"; [ "$fail" -eq 0 ]
