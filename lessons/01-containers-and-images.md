# Lesson 1: Containers and images

## Scenario
Developers say "it works on my machine". Operations needs the same thing to run identically on a laptop, a test server and production. Containers package an application with everything it needs, so it runs the same everywhere. You start by running real software from public images, then look inside.

## Concept
- An **image** is a read-only template (layers of files + metadata). A **container** is a running instance of an image: an ordinary Linux process isolated with namespaces (what it can see) and cgroups (what it can use).
- Containers are **not virtual machines**: they share the host's kernel, start in a second, and use megabytes, not gigabytes.
- **Registries** (Docker Hub, GHCR, ECR) store images; `docker pull` downloads, `docker run` starts.
- Container filesystems are **disposable**: delete the container and its changes are gone, unless data is on a **volume**.

## Do it
Run these in your Ubuntu/WSL2 terminal.
```bash
docker version                                  # client and server (daemon) both answer
docker run --rm hello-world                     # --rm deletes the container when it exits
docker run -d --name web1 -p 8088:80 nginx:1.27-alpine   # -d background, -p host:container port
docker ps                                       # running containers
curl -s localhost:8088 | head -5                # nginx answers
docker logs web1                                # stdout/stderr of the container: your first debugging tool
docker exec -it web1 sh                         # open a shell INSIDE the container (type exit to leave)
#   inside: ps; id; cat /etc/os-release; ls /usr/share/nginx/html
docker inspect web1 | head -40                  # everything Docker knows, as JSON
docker stats --no-stream                        # CPU and memory per container
docker images                                   # images on this machine and their sizes
docker history nginx:1.27-alpine                # the layers that make up the image
docker stop web1 && docker rm web1              # stop, then delete
```
See the process from the host's point of view: run `docker run -d --name sleepy alpine sleep 300`, then `ps aux | grep "sleep 300"` on the host. It is a normal process. `docker rm -f sleepy` cleans up.

## Break it / fix it
1. Start two containers both publishing port 8088. Read the "port is already allocated" error and fix it by choosing another host port.
2. `docker run --name web1 ...` again without removing the old one: read the "name is already in use" error. Use `docker rm`.
3. Put a file inside a container (`docker exec web1 sh -c 'echo hi > /tmp/x'`), remove and recreate the container, and show the file is gone. This is why databases need volumes (Lesson 3).
4. Limit memory: `docker run --rm -m 20m alpine sh -c 'tail /dev/zero'` is killed (OOM). Check `echo $?` (137 = killed by signal 9).

## Check yourself
1. How is a container different from a virtual machine?
2. What is the difference between an image and a container?
3. Why is `docker exec` useful, and why should you never "fix" a production container by editing it that way?
4. What does `-p 8088:80` mean?
5. Exit code 137: what happened?

## Your turn
Run `redis:7-alpine` in the background, connect with `docker exec -it <name> redis-cli`, `SET greeting hello`, `GET greeting`, then remove the container and prove the data is gone.
