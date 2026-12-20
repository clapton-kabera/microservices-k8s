module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = "${var.project}-eks"
  kubernetes_version = var.kubernetes_version

  # Lets kubectl on your laptop reach the API server.
  endpoint_public_access = true

  # Gives the IAM identity running Terraform admin access to the cluster.
  # Without it kubectl says "Unauthorized".
  enable_cluster_creator_admin_permissions = true

  # EKS Auto Mode: AWS runs the nodes, CoreDNS, networking and the load
  # balancer controller. No node groups to size and nothing to install.
  compute_config = {
    enabled    = true
    node_pools = ["general-purpose"]
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets
}
