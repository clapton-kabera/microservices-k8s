#!/usr/bin/env bash
# Build both app images and push them to ECR with one tag.
#
#   ./scripts/push.sh v1
#
# Repositories are IMMUTABLE: a tag can only be pushed once. For a new build
# use a new tag (v2, v3, ...). Exception: after a nightly teardown the
# repositories are new and empty, so pushing v1 again is fine.
#
# Builds linux/amd64 by default (what ECS and the EKS manifests run).
# Override with PLATFORMS=linux/amd64,linux/arm64 if you need multi-arch.
set -euo pipefail

TAG="${1:?usage: push.sh <tag>   e.g. push.sh v1}"
PLATFORMS="${PLATFORMS:-linux/amd64}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF="terraform -chdir=$ROOT/infra/foundation"

REGION="$($TF output -raw region)"
FRONTEND_REPO="$($TF output -raw frontend_repository_url)"
BACKEND_REPO="$($TF output -raw backend_repository_url)"
REGISTRY="${BACKEND_REPO%%/*}"

echo "==> Logging in to $REGISTRY"
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

for app in backend frontend; do
  if [[ "$app" == backend ]]; then repo="$BACKEND_REPO"; else repo="$FRONTEND_REPO"; fi
  echo "==> Building and pushing $repo:$TAG ($PLATFORMS)"
  docker buildx build \
    --platform "$PLATFORMS" \
    --tag "$repo:$TAG" \
    --push \
    "$ROOT/app/$app"
done

echo "==> Done. Images in ECR:"
for repo in shopnow-backend shopnow-frontend; do
  aws ecr describe-images --region "$REGION" --repository-name "$repo" \
    --query 'imageDetails[].imageTags[]' --output text | sed "s/^/    $repo: /"
done
