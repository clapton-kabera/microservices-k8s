# ECS (Fargate) vs EKS (Auto Mode) for ShopNow

> Fill every cell from your own runs. Times come from `docs/notes.md`,
> costs from the AWS Pricing Calculator for your region.

## Recommendation

<!-- Two or three sentences: which one, for ShopNow as it is today, and the
     two or three reasons that decide it. Then: what would change your mind. -->

## Measurements

| Dimension | ECS (Fargate) | EKS (Auto Mode) |
|---|---|---|
| Lines of config to deploy the app (`wc -l`) | `infra/ecs-app/*.tf`: | `k8s/*.yaml`: |
| Time to create the cluster | | |
| Time to deploy the app (first time) | | |
| Time to roll out a new version (v1 -> v2) | | |
| Backend kill: seconds of errors | | |
| Postgres kill: seconds to recovery | | |
| Hourly cost: control plane | none | |
| Hourly cost: compute for this app | | |
| Hourly cost: load balancer | | |

## Qualitative

| Dimension | ECS (Fargate) | EKS (Auto Mode) |
|---|---|---|
| Service discovery | Cloud Map DNS, configured per service | Built-in CoreDNS + Services |
| Load balancing | ALB, target group, listener written by hand | Generated from an Ingress |
| Network isolation between services | Security groups per service | None by default (NetworkPolicy needed) |
| Secrets | Native `secrets` from SSM | Kubernetes Secret, synced by a script |
| Observability out of the box | | |
| Local-to-cloud parity | | |
| Portability (other clouds, on-prem) | | |
| Ecosystem and tooling | | |
| Skills needed on the team | | |
| Operational burden (upgrades, versions) | | |
