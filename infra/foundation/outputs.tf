# Read by ../ecs-app (terraform_remote_state) and by the scripts in /scripts.

output "region" {
  value = var.region
}

output "project" {
  value = var.project
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "vpc_cidr" {
  value = module.vpc.vpc_cidr_block
}

output "public_subnet_ids" {
  value = module.vpc.public_subnets
}

output "private_subnet_ids" {
  value = module.vpc.private_subnets
}

output "frontend_repository_url" {
  value = aws_ecr_repository.app["frontend"].repository_url
}

output "backend_repository_url" {
  value = aws_ecr_repository.app["backend"].repository_url
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "ecs_cluster_arn" {
  value = aws_ecs_cluster.this.arn
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "db_password_parameter_name" {
  value = aws_ssm_parameter.db_password.name
}

output "db_password_parameter_arn" {
  value = aws_ssm_parameter.db_password.arn
}

output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}
