# Lesson 3: Docker Compose (the whole platform on one machine)

## Scenario
The shop has four parts: web, API, a Postgres database and a Redis cache. Developers need all four running together, in the right order, with one command. Compose describes the whole stack in one file.

## Concept
- `compose/docker-compose.yml` defines **services**, **networks** and **volumes**.
- **Service discovery:** containers on the same network reach each other by service name. The API connects to host `db`, and nginx proxies to `api`. No IP addresses.
- **Two networks** (`frontend`, `backend`): the web container cannot reach the database at all. Network segmentation, the container way.
- **Volumes:** the database stores data in the named volume `dbdata`, so it survives `docker compose down`.
- **Health checks and `depends_on: condition: service_healthy`** start things in the right order.
- **Configuration via environment variables** from a `.env` file that is git-ignored. Secrets never go in the image or the repo.

## Do it
```bash
cd compose
bash ../scripts/lab-secrets.sh               # creates .env with a random database password
docker compose up -d --build                 # build images, create networks and volume, start everything
docker compose ps                            # all four should be (healthy)
curl -s localhost:8080/healthz               # web
curl -s -X POST localhost:8080/api/orders -H 'Content-Type: application/json' -d '{"item":"switch","quantity":2}'
curl -s localhost:8080/api/orders
curl -s localhost:8080/api/stats; curl -s localhost:8080/api/stats    # second answer says "cached": true (Redis)
docker compose logs -f api                   # follow the API log (Ctrl+C to stop)
docker compose exec db psql -U shop -d shop -c 'select * from orders;'   # look at the data directly
docker compose exec web wget -qO- http://api:8000/health                 # web reaches api by NAME
docker compose exec web sh -c 'nc -zv db 5432' ; echo "exit=$?"         # fails: web is not on the backend network
docker compose down                          # remove containers and networks; keeps the volume
docker compose up -d && curl -s localhost:8080/api/orders                # the order is still there
```
Open http://localhost:8080 in a browser and place orders.

## Break it / fix it
1. `docker compose stop db` then request `/api/orders`: 500 error from the API. Check `docker compose logs api` and `curl localhost:8080/ready` equivalent (`docker compose exec api python -c ...`). Start `db` again and watch it recover.
2. Change `DB_PASSWORD` in `.env` only, and `docker compose up -d`: the API cannot log in (the database keeps its old password inside the volume). Fix it by restoring the password, or `docker compose down -v` to wipe the data (careful: `-v` deletes the volume).
3. `docker compose up -d --scale api=3`: nginx still works through the name `api` (Docker's DNS spreads requests). Scale back to 1.

## Check yourself
1. Why can the API reach `db` by name?
2. Why is `db` only on the `backend` network?
3. What is the difference between `docker compose down` and `down -v`?
4. Why is `.env` in `.gitignore` while `.env.example` is committed?
5. What does `depends_on: condition: service_healthy` add compared with plain `depends_on`?

## Your turn
Add a fifth service to the compose file: `adminer` (a database web UI, image `adminer`) on the backend network only, published on port 8082. Find out what you must change to be able to reach it from your browser, and why that is a security trade-off.
