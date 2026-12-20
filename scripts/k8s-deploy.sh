#!/usr/bin/env bash
# Deploy ShopNow to EKS.
#
#   ./scripts/k8s-deploy.sh v1
#
# 1. Points kubectl at the cluster
# 2. Creates the Secret from SSM Parameter Store (same password ECS uses)
# 3. Fills the image placeholders in k8s/*.yaml and applies everything
# 4. Waits for rollouts and prints the Ingress address
set -euo pipefail

TAG="${1:?usage: k8s-deploy.sh <tag>   e.g. k8s-deploy.sh v1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF="terraform -chdir=$ROOT/infra/foundation"
NS=shopnow

REGION="$($TF output -raw region)"
CLUSTER="$($TF output -raw eks_cluster_name)"
FRONTEND_REPO="$($TF output -raw frontend_repository_url)"
BACKEND_REPO="$($TF output -raw backend_repository_url)"
PARAM="$($TF output -raw db_password_parameter_name)"

echo "==> kubectl -> $CLUSTER"
aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" >/dev/null

echo "==> Namespace and Secret"
kubectl apply -f "$ROOT/k8s/00-namespace.yaml"
DB_PASSWORD="$(aws ssm get-parameter --region "$REGION" --name "$PARAM" \
  --with-decryption --query Parameter.Value --output text)"
# create --dry-run | apply = "create or update", and the value never touches disk.
kubectl -n "$NS" create secret generic shopnow-db \
  --from-literal=DB_PASSWORD="$DB_PASSWORD" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Applying manifests with images $BACKEND_REPO:$TAG and $FRONTEND_REPO:$TAG"
for f in "$ROOT"/k8s/*.yaml; do
  sed -e "s#BACKEND_IMAGE#${BACKEND_REPO}:${TAG}#g" \
      -e "s#FRONTEND_IMAGE#${FRONTEND_REPO}:${TAG}#g" \
      -e "s#IMAGE_TAG#${TAG}#g" "$f"
  echo "---"
done | kubectl apply -f -

echo "==> Waiting for rollouts (first run: Auto Mode launches a node, ~1-2 min)"
for d in postgres redis backend frontend; do
  kubectl -n "$NS" rollout status "deploy/$d" --timeout=300s
done

echo "==> Waiting for the load balancer address"
for _ in $(seq 1 40); do
  ADDR="$(kubectl -n "$NS" get ingress shopnow \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  [[ -n "$ADDR" ]] && break
  sleep 10
done

if [[ -n "${ADDR:-}" ]]; then
  echo "==> App URL: http://$ADDR   (DNS can take another minute or two)"
else
  echo "!! No address yet. Check: kubectl -n $NS describe ingress shopnow"
fi
