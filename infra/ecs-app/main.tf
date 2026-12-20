terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# This stack is layered on top of ../foundation and reads its outputs from the
# local state file. Apply foundation first; destroy this stack first.
data "terraform_remote_state" "foundation" {
  backend = "local"
  config = {
    path = "${path.module}/../foundation/terraform.tfstate"
  }
}

locals {
  f       = data.terraform_remote_state.foundation.outputs
  project = local.f.project

  namespace     = "${local.project}.local"
  log_group     = "/ecs/${local.project}"
  backend_image = "${local.f.backend_repository_url}:${var.image_tag}"
  front_image   = "${local.f.frontend_repository_url}:${var.image_tag}"

  # Pulled from the ECR Public mirror of Docker Official Images: same images
  # as Docker Hub, without Docker Hub's anonymous pull rate limit.
  postgres_image = "public.ecr.aws/docker/library/postgres:16-alpine"
  redis_image    = "public.ecr.aws/docker/library/redis:7-alpine"
}

provider "aws" {
  region = local.f.region

  default_tags {
    tags = {
      Project   = local.project
      Stack     = "ecs-app"
      ManagedBy = "terraform"
    }
  }
}

variable "image_tag" {
  description = "Tag of the frontend and backend images in ECR (see scripts/push.sh)"
  type        = string
  default     = "v1"
}

variable "db_name" {
  type    = string
  default = "shopnow"
}

variable "db_user" {
  type    = string
  default = "shopnow"
}

variable "frontend_count" {
  type    = number
  default = 2
}

variable "backend_count" {
  type    = number
  default = 2
}
