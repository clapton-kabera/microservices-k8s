# One database password, generated once and stored encrypted in SSM Parameter
# Store. ECS injects it into tasks; scripts/k8s-deploy.sh copies it into a
# Kubernetes Secret. Neither the password nor a file containing it is in git.
#
# Note: Terraform state does contain it in plain text. That's why state is
# git-ignored, and why production state lives in an encrypted S3 bucket.
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "aws_ssm_parameter" "db_password" {
  name  = "/${var.project}/db/password"
  type  = "SecureString"
  value = random_password.db.result
}
