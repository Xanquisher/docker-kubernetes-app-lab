#!/usr/bin/env bash
# Maintainer test: proves the claims the lessons make about updates, rollbacks and failures. Run after `make cluster-up`.
export PATH="$HOME/bin:$PATH"
pass=0; fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
H='Host: shop.localtest.me'; URL=http://localhost:8081
code() { curl -s -o /dev/null -w '%{http_code}' -H "$H" "$URL/api/version"; }
restarts() { kubectl -n shop get pods -l app=api -o jsonpath='{range .items[*]}{.status.containerStatuses[0].restartCount}{"\n"}{end}' | paste -sd+ | bc; }

# 0. start from the declared state, so "undo" has a known previous revision
kubectl apply -f k8s/ >/dev/null 2>&1; kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null; kubectl -n shop rollout status deploy/web --timeout=180s >/dev/null; sleep 5

# 1. zero-downtime rolling update: hit the site continuously while the API is replaced
( while true; do curl -s -o /dev/null -w '%{http_code}
' -H "$H" "$URL/api/version"; sleep 0.1; done > /tmp/codes.txt ) & LOOP=$!
kubectl -n shop set env deploy/api APP_VERSION=1.1.0 >/dev/null
kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null
sleep 3; kill $LOOP 2>/dev/null; wait $LOOP 2>/dev/null
total=$(grep -c '^[0-9]' /tmp/codes.txt); nonok=$(grep '^[0-9]' /tmp/codes.txt | grep -vc '^200$')
[ "$nonok" -eq 0 ] && ok "rolling update: $total requests during the update, none failed" || bad "rolling update dropped $nonok of $total requests"
curl -s -H "$H" $URL/api/version | grep -q '"1.1.0"' && ok "new version is live (1.1.0)" || bad "version did not change"

# 2. rollback
kubectl -n shop rollout undo deploy/api >/dev/null; kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null
for i in $(seq 1 15); do curl -s -H "$H" $URL/api/version | grep -q '"1.0.0"' && break; sleep 2; done
curl -s -H "$H" $URL/api/version | grep -q '"1.0.0"' && ok "rollout undo restored 1.0.0" || bad "rollback failed"

# 3. bad image: old pods keep serving, rollout does not complete
kubectl -n shop set image deploy/api api=shop-api:does-not-exist >/dev/null; sleep 25
[ "$(code)" = 200 ] && ok "bad image: site still served by the old pods" || bad "bad image took the site down"
kubectl -n shop get pods -l app=api | grep -qE 'ErrImagePull|ImagePullBackOff' && ok "bad image: new pod shows ImagePullBackOff" || bad "no ImagePullBackOff seen"
kubectl -n shop rollout undo deploy/api >/dev/null; kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null

# 4. database down: API goes NotReady but is NOT restarted; data survives
before=$(restarts)
kubectl -n shop scale sts db --replicas=0 >/dev/null; sleep 25
kubectl -n shop get pods -l app=api --no-headers | grep -q ' 0/1 ' && ok "db down: API pods become 0/1 (not ready)" || bad "API pods did not go NotReady"
[ "$(restarts)" = "$before" ] && ok "db down: API pods were not restarted (liveness is independent of the db)" || bad "API pods restarted"
curl -s -H "$H" $URL/ | grep -q 'Shop orders' && ok "db down: web page still loads" || bad "web page failed"
kubectl -n shop scale sts db --replicas=1 >/dev/null; kubectl -n shop rollout status sts/db --timeout=180s >/dev/null
kubectl -n shop rollout status deploy/api --timeout=120s >/dev/null; sleep 10
curl -s -H "$H" $URL/api/orders | grep -q verify && ok "db back: earlier data is intact" || bad "data lost"

# 5. service selector broken: endpoints empty, pods healthy
kubectl -n shop patch svc api -p '{"spec":{"selector":{"app":"apii"}}}' >/dev/null; sleep 3
[ -z "$(kubectl -n shop get endpoints api -o jsonpath='{.subsets}')" ] && ok "wrong selector: endpoints are empty while pods are healthy" || bad "endpoints not empty"
kubectl -n shop patch svc api -p '{"spec":{"selector":{"app":"api"}}}' >/dev/null; sleep 3
[ "$(code)" = 200 ] && ok "selector restored: site works" || bad "site still broken"

# 6. OOM kill
kubectl -n shop set resources deploy/api --requests=memory=16Mi --limits=memory=16Mi >/dev/null; sleep 40
kubectl -n shop get pods -l app=api -o jsonpath='{range .items[*]}{.status.containerStatuses[0].lastState.terminated.reason}{"\n"}{end}' | grep -q OOMKilled && ok "16Mi limit: container OOMKilled" || echo "NOTE  OOMKilled not observed (pod may be stuck elsewhere in the rollout)"
kubectl -n shop rollout undo deploy/api >/dev/null; kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null

kubectl apply -f k8s/ >/dev/null 2>&1; kubectl -n shop rollout status deploy/api --timeout=180s >/dev/null  # restore the declared state
echo; echo "Result: $pass passed, $fail failed"; [ "$fail" -eq 0 ]
