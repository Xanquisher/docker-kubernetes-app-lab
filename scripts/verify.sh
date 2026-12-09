#!/usr/bin/env bash
# End-to-end checks for the Kubernetes deployment. Prints PASS/FAIL. Run from the repo root.
export PATH="$HOME/bin:$PATH"
pass=0; fail=0
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; fail=$((fail+1)); fi; }
H='Host: shop.localtest.me'
URL=http://localhost:8081
check "cluster has 3 Ready nodes"                  bash -c "test \$(kubectl get nodes --no-headers | grep -c ' Ready') -eq 3"
check "db StatefulSet is ready (1/1)"              bash -c "kubectl -n shop get sts db -o jsonpath='{.status.readyReplicas}' | grep -qx 1"
check "api has 2 ready replicas"                   bash -c "test \$(kubectl -n shop get deploy api -o jsonpath='{.status.readyReplicas}') -ge 2"
check "web has 2 ready replicas"                   bash -c "test \$(kubectl -n shop get deploy web -o jsonpath='{.status.readyReplicas}') -ge 2"
check "database has a bound persistent volume"     bash -c "kubectl -n shop get pvc data-db-0 -o jsonpath='{.status.phase}' | grep -qx Bound"
check "pods are spread over 2+ worker nodes"       bash -c "test \$(kubectl -n shop get pods -l 'app in (api,web)' -o jsonpath='{range .items[*]}{.spec.nodeName}{\"\n\"}{end}' | sort -u | wc -l) -ge 2"
check "ingress serves the web page"                bash -c "curl -sf -H '$H' $URL/ | grep -q 'Shop orders'"
check "ingress -> web -> api health"               bash -c "curl -sf -H '$H' $URL/api/version | grep -q version"
check "create an order through the whole chain"    bash -c "curl -sf -H '$H' -H 'Content-Type: application/json' -X POST $URL/api/orders -d '{\"item\":\"verify\",\"quantity\":1}' | grep -q '\"id\"'"
check "order is listed back from Postgres"         bash -c "curl -sf -H '$H' $URL/api/orders | grep -q verify"
check "stats are served from Redis on 2nd call"    bash -c "curl -sf -H '$H' $URL/api/stats >/dev/null; curl -sf -H '$H' $URL/api/stats | grep -q '\"cached\":true'"
check "api exposes Prometheus metrics"             bash -c "kubectl -n shop exec deploy/web -- wget -qO- http://api:8000/metrics | grep -q shop_orders_created_total"
check "HPA has a CPU reading (waits up to 2 min)"   bash -c "for i in \$(seq 1 24); do kubectl -n shop get hpa api -o jsonpath='{.status.currentMetrics}' | grep -q cpu && exit 0; sleep 5; done; exit 1"
check "PodDisruptionBudget exists for api"         kubectl -n shop get pdb api
check "pods run as non-root (api)"                 bash -c "kubectl -n shop exec deploy/api -- id -u | grep -qx 10001"
check "data survives deleting the db pod"          bash -c "kubectl -n shop delete pod db-0 --wait=true >/dev/null; kubectl -n shop wait --for=condition=ready pod/db-0 --timeout=120s >/dev/null; sleep 3; curl -sf -H '$H' $URL/api/orders | grep -q verify"
echo; echo "Result: $pass passed, $fail failed"; [ "$fail" -eq 0 ]
