# Cloud Map creates a private Route 53 zone "shopnow.local" inside the VPC.
# Each ECS service below registers its tasks' IPs as A records, so
# backend.shopnow.local resolves to every running backend task.
resource "aws_service_discovery_private_dns_namespace" "this" {
  name        = local.namespace
  description = "ShopNow internal service discovery"
  vpc         = local.f.vpc_id
}

resource "aws_service_discovery_service" "this" {
  for_each = toset(["backend", "postgres", "redis"])

  name = each.key

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.this.id

    # MULTIVALUE: answer with up to 8 healthy task IPs, so clients spread
    # load across tasks. A short TTL means a replaced task's new IP is
    # picked up within ~10 seconds.
    routing_policy = "MULTIVALUE"

    dns_records {
      type = "A"
      ttl  = 10
    }
  }

  # Lets destroy succeed even if instances are still registered.
  force_destroy = true
}
