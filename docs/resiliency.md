# Resiliency tests

Method: `./scripts/probe.sh <url> 0.5 | tee docs/<platform>-test-<n>.log` in
one terminal, the platform watch command in a second, the kill in a third.

| Test | What is killed | Expected |
|---|---|---|
| 1 | One backend (of 2, stateless) | Few or no errors; replacement within ~1 min |
| 2 | One frontend (of 2, behind the ALB) | A few errors at most; replacement registers with the ALB |
| 3 | Postgres (1, stateful, ephemeral disk) | `db=down` for a while, then recovery; data reset |

## Commands

**ECS**

```bash
aws ecs list-tasks --cluster shopnow --service-name backend
aws ecs stop-task --cluster shopnow --task <task-id> --reason "resiliency test"
aws ecs describe-services --cluster shopnow --services backend \
  --query 'services[0].events[:5].[createdAt,message]' --output table
```

**EKS**

```bash
kubectl -n shopnow get pods -w                       # terminal B
kubectl -n shopnow delete pod <backend-pod>          # graceful delete
kubectl -n shopnow exec <backend-pod> -- sh -c 'kill 1'   # crash: container restart
```

## Results

| Test | ECS: seconds of errors | ECS: seconds to replacement | EKS: seconds of errors | EKS: seconds to replacement |
|---|---|---|---|---|
| 1 · backend | | | | |
| 2 · frontend | | | | |
| 3 · postgres | | | | |

## Observations

<!-- One short paragraph per test: what happened, and why (the mechanism). -->
