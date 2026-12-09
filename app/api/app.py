"""Orders API: the backend of the shop platform.
Postgres stores orders, Redis caches the stats endpoint, Prometheus scrapes /metrics."""
import os
import time

import psycopg2
import redis
from flask import Flask, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
VERSION = os.getenv("APP_VERSION", "1.0.0")

REQUESTS = Counter("shop_api_requests_total", "HTTP requests", ["endpoint", "status"])
LATENCY = Histogram("shop_api_request_seconds", "Request latency", ["endpoint"])
ORDERS_CREATED = Counter("shop_orders_created_total", "Orders created")

cache = redis.Redis(host=os.getenv("REDIS_HOST", "redis"), port=6379, socket_connect_timeout=2, decode_responses=True)


def db():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "db"), dbname=os.getenv("DB_NAME", "shop"),
        user=os.getenv("DB_USER", "shop"), password=os.environ["DB_PASSWORD"], connect_timeout=3,
    )


def init_schema():
    """Create the table if missing. Retries because the database may still be starting."""
    for attempt in range(30):
        try:
            with db() as conn, conn.cursor() as cur:
                cur.execute("""CREATE TABLE IF NOT EXISTS orders (
                    id SERIAL PRIMARY KEY, item TEXT NOT NULL, quantity INT NOT NULL DEFAULT 1,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT now())""")
            return
        except psycopg2.OperationalError as exc:
            print(f"database not ready (attempt {attempt + 1}): {exc}", flush=True)
            time.sleep(2)
    raise SystemExit("database never became ready")


def timed(endpoint):
    def wrap(fn):
        def inner(*a, **kw):
            start = time.time()
            resp = fn(*a, **kw)
            status = resp[1] if isinstance(resp, tuple) else 200
            REQUESTS.labels(endpoint, str(status)).inc()
            LATENCY.labels(endpoint).observe(time.time() - start)
            return resp
        inner.__name__ = fn.__name__
        return inner
    return wrap


@app.get("/health")
def health():
    """Liveness: is the process alive? Must NOT depend on the database."""
    return jsonify(status="ok", version=VERSION)


@app.get("/ready")
def ready():
    """Readiness: can this instance serve traffic? Checks both dependencies."""
    try:
        with db() as conn, conn.cursor() as cur:
            cur.execute("SELECT 1")
        cache.ping()
    except Exception as exc:  # noqa: BLE001
        return jsonify(status="not ready", error=str(exc)), 503
    return jsonify(status="ready")


@app.get("/api/version")
def version():
    return jsonify(version=VERSION, pod=os.getenv("HOSTNAME", "unknown"))


@app.get("/api/orders")
@timed("list_orders")
def list_orders():
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, item, quantity, created_at FROM orders ORDER BY id DESC LIMIT 50")
        rows = [{"id": r[0], "item": r[1], "quantity": r[2], "created_at": r[3].isoformat()} for r in cur.fetchall()]
    return jsonify(rows)


@app.post("/api/orders")
@timed("create_order")
def create_order():
    body = request.get_json(silent=True) or {}
    item = str(body.get("item", "")).strip()
    qty = int(body.get("quantity", 1))
    if not item or qty < 1:
        return jsonify(error="item is required and quantity must be >= 1"), 400
    with db() as conn, conn.cursor() as cur:
        cur.execute("INSERT INTO orders (item, quantity) VALUES (%s, %s) RETURNING id", (item, qty))
        new_id = cur.fetchone()[0]
    cache.delete("stats")
    ORDERS_CREATED.inc()
    return jsonify(id=new_id, item=item, quantity=qty), 201


@app.get("/api/stats")
@timed("stats")
def stats():
    """Cached for 10 seconds in Redis to show a real cache pattern."""
    cached = cache.get("stats")
    if cached:
        return jsonify(total_orders=int(cached), cached=True)
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT count(*) FROM orders")
        total = cur.fetchone()[0]
    cache.setex("stats", 10, total)
    return jsonify(total_orders=total, cached=False)


@app.get("/metrics")
def metrics():
    return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}


init_schema()
