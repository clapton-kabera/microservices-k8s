resource "aws_lb" "this" {
  name               = "${local.project}-ecs"
  load_balancer_type = "application"
  internal           = false
  subnets            = local.f.public_subnet_ids
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "frontend" {
  name     = "${local.project}-ecs-frontend"
  port     = 3000
  protocol = "HTTP"
  vpc_id   = local.f.vpc_id

  # awsvpc tasks have their own IPs, so the ALB targets IPs, not instances.
  target_type = "ip"

  # How long a stopping task keeps receiving in-flight requests. The 300 s
  # default makes deploys and the resiliency demo very slow.
  deregistration_delay = 10

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend.arn
  }
}
