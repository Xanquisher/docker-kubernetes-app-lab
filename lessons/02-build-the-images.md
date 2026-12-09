# Lesson 2: Building your own images (Dockerfile)

## Scenario
The company's own application is not on Docker Hub. You write a `Dockerfile` that builds it into an image that is small, repeatable and safe to run. The shop platform has two images to build: `app/api` (Python) and `app/web` (nginx).

## Concept
- A **Dockerfile** is a recipe. Each instruction (`FROM`, `COPY`, `RUN`) creates a **layer**. Docker caches layers, so order matters: put things that change rarely (installing dependencies) before things that change often (your code).
- **Good practice** (all used in `app/api/Dockerfile`):
  - Small base image (`python:3.12-slim`, `-alpine`).
  - Copy `requirements.txt` first, install, then copy code (cache).
  - **Run as non-root** (`USER 10001`). If the app is compromised, the attacker is not root in the container.
  - Pin versions (`flask==3.1.0`) so builds are reproducible.
  - A `HEALTHCHECK` so Docker knows whether the app is really working.
  - Use a production server (`gunicorn`), not a development one.
- `.dockerignore` keeps junk and secrets out of the build.

## Do it
```bash
cd app/api && cat Dockerfile                # read every line; each has a reason in the comments
docker build -t shop-api:1.0.0 .            # -t names the image; "." is the build context
docker images shop-api                      # size
docker history shop-api:1.0.0               # layers and sizes; find the pip install layer (the biggest)
# prove the cache: change one line in app.py, rebuild, and watch "CACHED" for the pip layer
echo "# touch" >> app.py && docker build -t shop-api:1.0.0 . ; git checkout app.py 2>/dev/null || sed -i '$d' app.py
cd ../web && docker build -t shop-web:1.0.0 .
docker run --rm shop-api:1.0.0 id           # uid=10001: not root
docker run --rm shop-api:1.0.0 python -c "import flask; print(flask.__version__)"
```

## Break it / fix it
1. Move `COPY app.py .` **above** the `pip install` and rebuild twice after editing `app.py`. The slow install now repeats every time. Restore the order and see why order matters.
2. Run the API image alone: `docker run --rm -e DB_PASSWORD=x shop-api:1.0.0`. It retries then exits because there is no database ("database not ready"). Read the log. This is exactly what Compose and Kubernetes health checks solve (Lessons 3 and 5).
3. Remove `USER 10001` temporarily, rebuild, and run `docker run --rm shop-api:1.0.0 id`. See `uid=0(root)`. Restore it.

## Check yourself
1. Why copy `requirements.txt` before the rest of the code?
2. Why run as a non-root user in a container?
3. What does `.dockerignore` protect against?
4. What is the difference between `CMD` and `RUN`?
5. Why pin dependency versions?

## Your turn
Add a `LABEL org.opencontainers.image.source` line to one Dockerfile, rebuild, and read it back with `docker inspect --format '{{json .Config.Labels}}' shop-api:1.0.0`.
