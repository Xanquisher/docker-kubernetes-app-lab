# Lesson 9: Clean up, and what comes next

```bash
make cluster-down        # delete the 3-node cluster (frees roughly 3-4 GB RAM)
make compose-down        # stop the Compose stack (add -v to delete its database volume)
docker system prune -af  # reclaim disk from unused images (this removes images you did not use recently)
```

## What you practised
Docker images and containers, Dockerfile best practice, Compose service discovery and network segmentation, a multi-node Kubernetes cluster, Deployments, StatefulSets and persistent storage, ConfigMaps and Secrets, probes, resource limits, ingress, rolling updates and rollbacks, autoscaling, PodDisruptionBudgets, Prometheus and Grafana, CI that tests the whole thing on every push, and a structured troubleshooting method.

## Not covered (honest limits)
- **NetworkPolicy:** kind's default network plugin does not enforce it; production needs Calico or Cilium.
- **Real secrets management:** Secrets here are random lab values kept in a git-ignored file. Use Vault, External Secrets or Sealed Secrets in real life.
- **Image registry and image scanning:** images are loaded into the cluster directly; production pushes signed images to a registry and scans them (Trivy).
- **Helm chart for the shop itself, GitOps (Argo CD), service mesh, cloud load balancers.**
- **High availability of the control plane and of the database** (one control-plane node, one Postgres pod).

The next project in this series deploys this same application onto AWS.
