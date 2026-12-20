resource "aws_ecr_repository" "app" {
  for_each = toset(["frontend", "backend"])

  name = "${var.project}-${each.key}"

  # A tag can never be overwritten: every change needs a new tag (v1, v2, ...),
  # so what runs in a cluster is always traceable to exactly one build.
  image_tag_mutability = "IMMUTABLE"

  # Lets `terraform destroy` remove repositories that still hold images.
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}
