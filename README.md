# ShopNow: ECS (Fargate) vs EKS benchmark

The same 4-tier app (frontend, backend API, Postgres, Redis) deployed three
ways: locally with Docker Compose, on Amazon ECS Fargate, and on Amazon EKS
Auto Mode, to decide which orchestrator suits ShopNow.

```
Browser -> ALB -> frontend (Node) --HTTP--> backend (Flask) -> Postgres
                                                           \-> Redis
```

| | Local | ECS (Fargate) | EKS (Auto Mode) |
|---|---|---|---|
| Defined in | `docker-compose.yml` | `infra/ecs-app/*.tf` | `k8s/*.yaml` |
| Load balancer | none (port 3000) | ALB, defined in Terraform | ALB, created from the Ingress |
| Service discovery | Compose DNS: `backend` | Cloud Map: `backend.shopnow.local` | CoreDNS: `backend` |
| DB password | `.env` | SSM Parameter Store, injected by ECS | SSM -> Kubernetes Secret |

## Repository layout

```
app/frontend, app/backend   Application code + Dockerfiles
docker-compose.yml          Local environment
infra/foundation/           Terraform: VPC, ECR, ECS cluster, EKS cluster, DB password
infra/ecs-app/              Terraform: everything ShopNow needs on ECS
k8s/                        Kubernetes manifests for EKS
scripts/                    push.sh, k8s-deploy.sh, probe.sh, teardown.sh
docs/                       App contract, explain-back, results, comparison
```

## Prerequisites

AWS CLI v2 (authenticated), Terraform >= 1.5, Docker with buildx, kubectl
1.35+, and the Session Manager plugin if you want ECS Exec.

## Run it

### 1. Locally

```bash
cp .env.example .env
docker compose up --build -d
open http://localhost:3000            # badge: DOCKER
./scripts/probe.sh http://localhost:3000
```

### 2. Foundation (about 15-20 min, mostly EKS)

```bash
cd infra/foundation
cp terraform.tfvars.example terraform.tfvars    # set your region
terraform init && terraform apply
cd ../..
```

### 3. Push images

```bash
./scripts/push.sh v1
```

### 4. ECS

```bash
terraform -chdir=infra/ecs-app init
terraform -chdir=infra/ecs-app apply            # var image_tag defaults to v1
terraform -chdir=infra/ecs-app output app_url   # ready after 2-3 min; badge: ECS
```

### 5. EKS

```bash
./scripts/k8s-deploy.sh v1                      # prints the app URL; badge: EKS
```

### 6. Ship a new version

```bash
./scripts/push.sh v2
terraform -chdir=infra/ecs-app apply -var image_tag=v2
./scripts/k8s-deploy.sh v2
```

`/api/info` reports `version: v2` once the rollout finishes.

### 7. Tear down (every evening)

```bash
./scripts/teardown.sh
```

Order matters. The ALB that EKS creates from the Ingress is not in Terraform
state, so Kubernetes resources must go first or `terraform destroy` hangs on
the VPC. The script handles the order.

## Design decisions

| Decision | Lab choice | Why | Production alternative |
|---|---|---|---|
| IaC layout | Two root modules: `foundation` and `ecs-app` | Rebuild the app layer in ~3 min without touching the 15-min EKS cluster | Same, with an S3 state backend and locking |
| EKS compute | Auto Mode | No node groups, no load balancer controller to install | Managed node groups or Karpenter + AWS Load Balancer Controller |
| Postgres, Redis | Containers, ephemeral storage | Same app on both platforms; no RDS wait | RDS and ElastiCache |
| ECS discovery | Cloud Map private DNS | Required by the brief | ECS Service Connect |
| Secrets | One SSM SecureString for both platforms | Single source of truth, nothing in git | Same, or Secrets Manager with rotation |
| Image tags | ECR `IMMUTABLE` | Every deployment traceable to one build | Same, tagged with the git SHA in CI |
| Base images for DBs | `public.ecr.aws/docker/library/*` | No Docker Hub rate limits from the shared NAT IP | Same, or a private ECR pull-through cache |
| Network | 2 AZs, one NAT gateway | Half the NAT cost | One NAT per AZ |

## Documentation

- [App contract](docs/app-contract.md): ports, env vars, endpoints
- [Explain-back questions](docs/explain-back.md): stage-by-stage review
- [Resiliency results](docs/resiliency.md)
- [ECS vs EKS comparison](docs/comparison.md)
- [Walkthrough script](docs/walkthrough.md)
