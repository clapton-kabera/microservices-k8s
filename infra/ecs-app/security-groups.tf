# The chain: internet -> ALB -> frontend -> backend -> postgres / redis.
# Each hop allows traffic only from the security group of the hop before it,
# not from IP ranges. A task that isn't the frontend can't reach the backend.

resource "aws_security_group" "alb" {
  name        = "${local.project}-alb"
  description = "Public ALB"
  vpc_id      = local.f.vpc_id
}

resource "aws_security_group" "frontend" {
  name        = "${local.project}-frontend"
  description = "Frontend tasks"
  vpc_id      = local.f.vpc_id
}

resource "aws_security_group" "backend" {
  name        = "${local.project}-backend"
  description = "Backend tasks"
  vpc_id      = local.f.vpc_id
}

resource "aws_security_group" "postgres" {
  name        = "${local.project}-postgres"
  description = "Postgres task"
  vpc_id      = local.f.vpc_id
}

resource "aws_security_group" "redis" {
  name        = "${local.project}-redis"
  description = "Redis task"
  vpc_id      = local.f.vpc_id
}

# --- Ingress ---------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from anywhere"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "frontend_from_alb" {
  security_group_id            = aws_security_group.frontend.id
  description                  = "App port from the ALB only"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
}

resource "aws_vpc_security_group_ingress_rule" "backend_from_frontend" {
  security_group_id            = aws_security_group.backend.id
  description                  = "API from the frontend only"
  referenced_security_group_id = aws_security_group.frontend.id
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
}

resource "aws_vpc_security_group_ingress_rule" "postgres_from_backend" {
  security_group_id            = aws_security_group.postgres.id
  description                  = "Postgres from the backend only"
  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "redis_from_backend" {
  security_group_id            = aws_security_group.redis.id
  description                  = "Redis from the backend only"
  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
}

# --- Egress ------------------------------------------------------------------
# All outbound allowed: tasks pull images and send logs through the NAT
# gateway, and the ALB must reach its targets. Tightening egress is a
# good production follow-up (VPC endpoints for ECR, S3 and CloudWatch).

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each = {
    alb      = aws_security_group.alb.id
    frontend = aws_security_group.frontend.id
    backend  = aws_security_group.backend.id
    postgres = aws_security_group.postgres.id
    redis    = aws_security_group.redis.id
  }

  security_group_id = each.value
  description       = "All outbound"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
