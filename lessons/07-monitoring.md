# Lesson 7: Monitoring with Prometheus and Grafana

## Scenario
"Is it up?" is not enough. You need to know request rate, latency, errors and resource use, and to see them change when you deploy or when load hits. Companies run Prometheus (collects metrics) and Grafana (draws them).

## Concept
- **Metrics** are numbers over time. The API exposes them at `/metrics` (`shop_api_requests_total`, `shop_api_request_seconds`, `shop_orders_created_total`).
- **Prometheus** *pulls* (scrapes) every 15 s. A **ServiceMonitor** (`monitoring/shop-servicemonitor.yaml`) tells it what to scrape; labels select the Service.
- **PromQL** queries metrics: `rate(counter[1m])` = per-second rate; `histogram_quantile(0.95, ...)` = 95th percentile latency.
- **Grafana** dashboards: here loaded automatically from a ConfigMap labelled `grafana_dashboard`.
- The **RED method**: Rate, Errors, Duration: the first three things to watch for any service.

## Do it
```bash
make monitoring-up                  # about 3-5 minutes; installs kube-prometheus-stack
bash scripts/verify-monitoring.sh   # Prometheus scrapes the API; Grafana loaded the dashboard
kubectl -n monitoring port-forward svc/kps-grafana 3000:80            # then browse http://localhost:3000   user admin, password in .lab-secrets.env (GRAFANA_ADMIN_PASSWORD)
kubectl -n monitoring port-forward svc/kps-kube-prometheus-stack-prometheus 9090:9090   # http://localhost:9090
```
In Prometheus (Status -> Targets) find the three `shop/api` targets (2 pods) as UP. In the query box try:
```
shop_api_requests_total
sum(rate(shop_api_requests_total[1m])) by (endpoint)
histogram_quantile(0.95, sum(rate(shop_api_request_seconds_bucket[5m])) by (le))
up{namespace="shop"}
sum(rate(container_cpu_usage_seconds_total{namespace="shop"}[1m])) by (pod)
```
In Grafana open Dashboards -> "Shop API". Generate traffic and watch the panels move:
```bash
for i in $(seq 1 200); do curl -s -o /dev/null -H 'Host: shop.localtest.me' http://localhost:8081/api/orders; done
```

## Break it / fix it
1. **Kill the metrics:** scale the API to 0 (`kubectl -n shop scale deploy api --replicas=0`), watch the `up` query drop and the dashboard "API pods up" show 0; restore.
2. **Slow endpoint:** make `/api/stats` slow by adding `time.sleep(0.5)` in `app.py`, rebuild as 1.2.0, deploy (Lesson 6), and watch the p95 latency panel rise. Roll back and watch it fall.
3. **Missing labels:** edit the ServiceMonitor selector to `app: wrong` and apply. The target disappears. This is the most common reason "my metrics are missing". Fix the selector.

## Check yourself
1. Does Prometheus push or pull, and what does that change for firewalls?
2. What is the difference between a counter and a histogram?
3. What are the RED metrics?
4. Why does `rate()` wrap a counter?
5. What connects a ServiceMonitor to a Service?

## Your turn
Add a Grafana panel (edit the ConfigMap JSON) that shows the percentage of requests with status other than 200 (`status!="200"`). Then add an alert rule idea to `docs/learning-log.md`: what threshold would you page someone for, and why?
