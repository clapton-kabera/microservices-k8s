# Explain-back

For each stage: deploy it yourself, then answer the questions **in your own
words**, without re-reading the code while you write. Then do the break-it
exercise: write your prediction *before* you run it. Send me the answers, the
prediction, and what actually happened.

Short answers are fine. "I don't know" is a fine answer too; it tells us what
to go over. Your answers for Stages 4 and 5 become `docs/ecs.md` and
`docs/eks.md`.

---

## Stage 1: Containers and Compose

1. Both Dockerfiles copy the dependency list before the application code.
   What does that buy you, and what happens to build time if you swap the order?
2. Why `USER 10001` (a number) instead of `USER appuser`? Which later
   stage depends on this?
3. Why the exec form `CMD ["node", "server.js"]`? Describe exactly what
   happens on `docker stop` if you use `CMD node server.js` instead.
4. Only the frontend publishes a port. How does the frontend reach the
   backend, and how does the backend find Postgres?
5. What does `depends_on: condition: service_healthy` guarantee, and what
   does it *not* guarantee once everything is running?
6. What survives `docker compose down`? What survives `docker compose down -v`?
7. What does `${POSTGRES_PASSWORD:?...}` do differently from `${POSTGRES_PASSWORD}`?

**Break it:** change the frontend's `BACKEND_URL` to `http://backend:5001`.
Predict: what the UI shows, what HTTP code the probe prints, and which
container's logs show the error. Run `docker compose up -d`, compare, revert.

---

## Stage 2: Terraform foundation

1. Why two root modules (`foundation` and `ecs-app`) instead of one? Name
   one benefit and one cost of the split.
2. What makes a subnet "public"? (Not its name.)
3. We use one NAT gateway. What stops working if its AZ goes down, and what
   keeps working?
4. What are the `kubernetes.io/role/elb` subnet tags for, and what symptom
   would you see in Stage 5 without them?
5. ECR tags are `IMMUTABLE`. What goes wrong in a team that deploys `latest`?
6. Where does the DB password live? List every place it exists in plain text.
7. After the apply, `kubectl get nodes` shows nothing. Why is that fine?
8. A teammate runs `kubectl get pods` against your cluster with their own
   AWS credentials and gets `Unauthorized`. Why, and what would you add?

**Break it (plan only, don't apply):** set `single_nat_gateway = false`
and run `terraform plan`. Predict how many resources get added and of which
types. Then estimate the extra monthly cost with the AWS Pricing Calculator.
Revert.

---

## Stage 3: Images in ECR

1. `push.sh` builds for `linux/amd64`. What error would ECS show if the
   image were ARM-only, and on which machines does that usually happen?
2. What does `aws ecr get-login-password` return, and roughly how long is it valid?
3. Try `./scripts/push.sh v1` a second time. What happens, and why is that
   a feature?

---

## Stage 4: ECS

1. Execution role vs task role: which one reads the DB password from SSM?
   If the backend needed to read from S3, which role gets that permission?
2. Walk the security group chain from the internet to Postgres. Which
   single rule could you delete so that the page still loads but products
   fail? What would the UI show?
3. The frontend calls `http://backend.shopnow.local:5000`. Trace what
   happens: who answers the DNS query, what does it return, who adds and
   removes those records, and what does the TTL of 10 s change?
4. Why does the target group use `target_type = "ip"`? What does
   `deregistration_delay = 10` change compared to the default?
5. Postgres has `deployment_minimum_healthy_percent = 0` and
   `deployment_maximum_percent = 100`. What would go wrong with the defaults?
6. There are two health checks on the frontend: the container's and the
   ALB's. Who acts on each one failing, and what do they do?
7. You push a `v2` image that crashes on start. What does the deployment
   circuit breaker do, and where do you see it happen?
8. A task died 10 minutes ago. Where do you find its last log lines and why
   it stopped?

**Break it:** comment out `aws_vpc_security_group_ingress_rule.backend_from_frontend`
and apply. Predict the UI, the probe output, and the frontend's log line
(the exact error type). Check, then restore it and time how long recovery takes.

---

## Stage 5: EKS

1. The frontend calls `http://backend:5000`. Trace the request: what does
   CoreDNS return, and how does it reach one of the two pods? Compare with
   the Cloud Map answer from Stage 4.
2. The backend's readiness probe is `/ready`, which fails when Postgres is
   down. What happens to the backend Service's endpoints when Postgres dies?
   What does the user see? Is that what you want? Argue both sides.
3. Why do resource *requests* matter more in Auto Mode than on Docker Compose?
4. Why does Postgres use `strategy: Recreate`?
5. On ECS, security groups stop Redis from talking to the frontend. What
   stops that on EKS as configured here? (Be honest.) What would you add?
6. Who created the ALB for the Ingress? Why isn't it in Terraform state, and
   what does that mean for teardown?
7. Why does a script create the Secret instead of a `secret.yaml` in git?
8. Pods set `runAsNonRoot: true`. Which Dockerfile line makes that work?

**Break it:** `kubectl -n shopnow scale deploy/postgres --replicas=0`.
Predict what `kubectl -n shopnow get endpoints backend` shows after
~15 s, and what the UI and probe show. Check, then scale back to 1 and time
the recovery.

---

## Stage 6: Resiliency

The measurements are yours (`docs/resiliency.md`). Then answer:

1. Killing one of two backends caused few or no errors. In which situation
   would it cause many?
2. On EKS, explain the difference between `kubectl delete pod` and
   `kubectl exec ... -- sh -c 'kill 1'`. Which controller acts in each case?
3. Compare the error windows you measured on ECS and EKS for the backend
   test. Explain the mechanism behind the difference.
4. After the Postgres test, the orders are gone. Give two production fixes
   and one trade-off of each.
