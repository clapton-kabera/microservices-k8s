# A service keeps N copies of a task definition running and replaces any that
# stop or fail their health check. That's the self-healing you test in Stage 6.

locals {
  private_subnets = local.f.private_subnet_ids
}

resource "aws_ecs_service" "postgres" {
  name                   = "postgres"
  cluster                = local.f.ecs_cluster_arn
  task_definition        = aws_ecs_task_definition.postgres.arn
  desired_count          = 1
  launch_type            = "FARGATE"
  enable_execute_command = true
  propagate_tags         = "SERVICE"

  # Stop the old task before starting a new one: two Postgres containers
  # with separate empty disks would only confuse things.
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  network_configuration {
    subnets          = local.private_subnets
    security_groups  = [aws_security_group.postgres.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.this["postgres"].arn
  }
}

resource "aws_ecs_service" "redis" {
  name                   = "redis"
  cluster                = local.f.ecs_cluster_arn
  task_definition        = aws_ecs_task_definition.redis.arn
  desired_count          = 1
  launch_type            = "FARGATE"
  enable_execute_command = true
  propagate_tags         = "SERVICE"

  network_configuration {
    subnets          = local.private_subnets
    security_groups  = [aws_security_group.redis.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.this["redis"].arn
  }
}

resource "aws_ecs_service" "backend" {
  name                   = "backend"
  cluster                = local.f.ecs_cluster_arn
  task_definition        = aws_ecs_task_definition.backend.arn
  desired_count          = var.backend_count
  launch_type            = "FARGATE"
  enable_execute_command = true
  propagate_tags         = "SERVICE"

  # A broken release (tasks keep failing) is rolled back automatically.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = local.private_subnets
    security_groups  = [aws_security_group.backend.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.this["backend"].arn
  }
}

resource "aws_ecs_service" "frontend" {
  name                   = "frontend"
  cluster                = local.f.ecs_cluster_arn
  task_definition        = aws_ecs_task_definition.frontend.arn
  desired_count          = var.frontend_count
  launch_type            = "FARGATE"
  enable_execute_command = true
  propagate_tags         = "SERVICE"

  # Give a new task time to boot before ALB health checks can kill it.
  health_check_grace_period_seconds = 30

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = local.private_subnets
    security_groups  = [aws_security_group.frontend.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend.arn
    container_name   = "frontend"
    container_port   = 3000
  }

  # The target group must be attached to a listener before a service can use it.
  depends_on = [aws_lb_listener.http]
}
