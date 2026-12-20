data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# EXECUTION role: used by the ECS agent *before* your container starts:
# pull the image from ECR, create log streams, read secrets to inject.
resource "aws_iam_role" "execution" {
  name               = "${local.project}-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "execution_managed" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "read_db_password" {
  statement {
    actions   = ["ssm:GetParameters"]
    resources = [local.f.db_password_parameter_arn]
  }
}

resource "aws_iam_role_policy" "execution_secrets" {
  name   = "read-db-password"
  role   = aws_iam_role.execution.id
  policy = data.aws_iam_policy_document.read_db_password.json
}

# TASK role: the identity of your *running code*. Our app calls no AWS APIs,
# so the only permissions are the ones ECS Exec needs to open a shell.
resource "aws_iam_role" "task" {
  name               = "${local.project}-ecs-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

data "aws_iam_policy_document" "ecs_exec" {
  statement {
    actions = [
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "task_exec" {
  name   = "ecs-exec"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.ecs_exec.json
}

resource "aws_cloudwatch_log_group" "ecs" {
  name              = local.log_group
  retention_in_days = 3
}
