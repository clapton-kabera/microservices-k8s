output "app_url" {
  description = "Open this in a browser (allow 2-3 minutes after the first apply)"
  value       = "http://${aws_lb.this.dns_name}"
}

output "cluster_name" {
  value = local.f.ecs_cluster_name
}

output "service_discovery_namespace" {
  value = local.namespace
}

output "log_group" {
  value = aws_cloudwatch_log_group.ecs.name
}

output "exec_into_frontend" {
  description = "Open a shell in a frontend task (needs the Session Manager plugin)"
  value       = "aws ecs execute-command --region ${local.f.region} --cluster ${local.f.ecs_cluster_name} --container frontend --interactive --command sh --task $(aws ecs list-tasks --region ${local.f.region} --cluster ${local.f.ecs_cluster_name} --service-name frontend --query 'taskArns[0]' --output text)"
}
