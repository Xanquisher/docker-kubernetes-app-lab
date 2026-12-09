# Run these on Linux, macOS or WSL2 with Docker, kind, kubectl and helm installed.
.PHONY: compose-up compose-down cluster-up cluster-down verify monitoring-up

compose-up:      ## stage 1: the whole shop with Docker Compose at http://localhost:8080
	cd compose && ( [ -f .env ] || cp .env.example .env ) && docker compose up -d --build

compose-down:    ## stop and remove the compose stack (add -v to also delete the database volume)
	cd compose && docker compose down

cluster-up:      ## stage 2: 3-node Kubernetes cluster + ingress + the shop at http://shop.localtest.me:8081
	bash scripts/cluster-up.sh

monitoring-up:   ## stage 3: Prometheus + Grafana + a dashboard for the shop API
	bash scripts/monitoring-up.sh

verify:          ## check the Kubernetes deployment end to end
	bash scripts/verify.sh

cluster-down:    ## delete the cluster
	bash scripts/cluster-down.sh
