# An ECS cluster on Fargate is only a namespace for services: there are no
# servers to create. Services and task definitions live in ../ecs-app.
resource "aws_ecs_cluster" "this" {
  name = var.project
}
