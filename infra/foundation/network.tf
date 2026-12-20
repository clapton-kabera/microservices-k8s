data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = var.project
  cidr = var.vpc_cidr
  azs  = local.azs

  # 10.0.0.0/24, 10.0.1.0/24 public; 10.0.10.0/24, 10.0.11.0/24 private
  public_subnets  = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 10)]

  # Private subnets reach the internet (ECR, Docker images) through one NAT
  # gateway. One per AZ would survive an AZ outage but doubles the cost.
  enable_nat_gateway = true
  single_nat_gateway = true

  # Cloud Map private DNS (ECS service discovery) needs both.
  enable_dns_support   = true
  enable_dns_hostnames = true

  # EKS Auto Mode uses these tags to choose subnets for load balancers.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}
