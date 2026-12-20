# Live walkthrough (about 15 minutes)

**Before you start (an hour ahead):** foundation applied, images pushed, ECS
and EKS deployed and both URLs loading. Two probe terminals open. Screenshots
of each step saved as a backup in case AWS is slow.

| # | Minutes | Show | Say |
|---|---|---|---|
| 1 | 2 | README: architecture + decision table | Same app, two orchestrators; the decisions and what production would change |
| 2 | 1 | `docker compose ps`, the UI with DOCKER badge | Containerized; only the frontend is exposed |
| 3 | 2 | `infra/` tree, `terraform plan` (no changes) | Two layers, why they're split, everything reproducible |
| 4 | 3 | ECS URL; Cloud Map with 2 backend instances; probe running; `stop-task` on a backend | Cloud Map DNS, security group chain, recovery in N s |
| 5 | 3 | EKS URL; `nslookup backend` pod; probe running; `kubectl delete pod` | Services + CoreDNS, Ingress -> ALB, recovery in N s |
| 6 | 3 | `docs/comparison.md` | The numbers, then the recommendation |
| 7 | 1 | `scripts/teardown.sh` (explain, don't run) | Why the order matters |

Prove service discovery live:

```bash
# EKS
kubectl -n shopnow run dns --rm -it --restart=Never --image=busybox:1.36 -- nslookup backend
# ECS (ECS Exec)
eval "$(terraform -chdir=infra/ecs-app output -raw exec_into_frontend)"
#   then inside:  getent hosts backend.shopnow.local
```
