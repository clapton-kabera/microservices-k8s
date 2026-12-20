# A task definition is ECS's equivalent of a Pod spec: image, CPU/memory,
# ports, env vars, secrets, health check and log settings for one task.

locals {
  # awslogs: each container's stdout/stderr goes to CloudWatch Logs, in
  # streams named <prefix>/<container>/<task-id>.
  logging = {
    for name in ["frontend", "backend", "postgres", "redis"] : name => {
      logDriver = "awslogs"
      options = {
        awslogs-group         = local.log_group
        awslogs-region        = local.f.region
        awslogs-stream-prefix = name
      }
    }
  }

  db_password_secret = [{
    name      = "DB_PASSWORD"
    valueFrom = local.f.db_password_parameter_arn
  }]
}

resource "aws_ecs_task_definition" "frontend" {
  family                   = "${local.project}-frontend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc" # every task gets its own ENI and private IP
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "frontend"
    image        = local.front_image
    essential    = true
    portMappings = [{ containerPort = 3000, protocol = "tcp" }]
    environment = [
      { name = "BACKEND_URL", value = "http://backend.${local.namespace}:5000" },
      { name = "APP_ENV", value = "ecs" },
    ]
    healthCheck = {
      command     = ["CMD", "wget", "-qO-", "http://127.0.0.1:3000/health"]
      interval    = 10
      timeout     = 3
      retries     = 3
      startPeriod = 10
    }
    logConfiguration = local.logging["frontend"]
  }])
}

resource "aws_ecs_task_definition" "backend" {
  family                   = "${local.project}-backend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "backend"
    image        = local.backend_image
    essential    = true
    portMappings = [{ containerPort = 5000, protocol = "tcp" }]
    environment = [
      { name = "DB_HOST", value = "postgres.${local.namespace}" },
      { name = "DB_PORT", value = "5432" },
      { name = "DB_NAME", value = var.db_name },
      { name = "DB_USER", value = var.db_user },
      { name = "REDIS_HOST", value = "redis.${local.namespace}" },
      { name = "APP_VERSION", value = var.image_tag },
    ]
    # Fetched from SSM by the execution role at task start; never in the
    # task definition itself.
    secrets = local.db_password_secret
    healthCheck = {
      command = ["CMD", "python", "-c",
      "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:5000/health', timeout=2).status == 200 else 1)"]
      interval    = 10
      timeout     = 3
      retries     = 3
      startPeriod = 15
    }
    logConfiguration = local.logging["backend"]
  }])
}

resource "aws_ecs_task_definition" "postgres" {
  family                   = "${local.project}-postgres"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # No volume: data lives on the task's ephemeral storage and is lost when
  # the task is replaced. Deliberate for the lab (see docs/resiliency.md).
  container_definitions = jsonencode([{
    name         = "postgres"
    image        = local.postgres_image
    essential    = true
    portMappings = [{ containerPort = 5432, protocol = "tcp" }]
    environment = [
      { name = "POSTGRES_DB", value = var.db_name },
      { name = "POSTGRES_USER", value = var.db_user },
    ]
    secrets = [{
      name      = "POSTGRES_PASSWORD"
      valueFrom = local.f.db_password_parameter_arn
    }]
    healthCheck = {
      command     = ["CMD-SHELL", "pg_isready -U $POSTGRES_USER -d $POSTGRES_DB"]
      interval    = 10
      timeout     = 3
      retries     = 5
      startPeriod = 20
    }
    logConfiguration = local.logging["postgres"]
  }])
}

resource "aws_ecs_task_definition" "redis" {
  family                   = "${local.project}-redis"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "redis"
    image        = local.redis_image
    essential    = true
    portMappings = [{ containerPort = 6379, protocol = "tcp" }]
    healthCheck = {
      command     = ["CMD", "redis-cli", "ping"]
      interval    = 10
      timeout     = 3
      retries     = 3
      startPeriod = 5
    }
    logConfiguration = local.logging["redis"]
  }])
}
