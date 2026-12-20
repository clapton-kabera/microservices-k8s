#!/usr/bin/env bash
# Destroy everything, in the only order that works:
#
#   1. Kubernetes resources  (the Ingress's ALB is NOT in Terraform state)
#   2. infra/ecs-app         (reads foundation's outputs, so goes first)
#   3. wait until no load balancers are left in the VPC
#   4. infra/foundation      (VPC, NAT, ECR, ECS cluster, EKS cluster)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_F="terraform -chdir=$ROOT/infra/foundation"
TF_E="terraform -chdir=$ROOT/infra/ecs-app"

read -r -p "This destroys ALL ShopNow infrastructure. Type 'destroy' to continue: " answer
[[ "$answer" == "destroy" ]] || { echo "Aborted."; exit 1; }

REGION="$($TF_F output -raw region 2>/dev/null || true)"
VPC="$($TF_F output -raw vpc_id 2>/dev/null || true)"
CLUSTER="$($TF_F output -raw eks_cluster_name 2>/dev/null || true)"

if [[ -n "$CLUSTER" ]]; then
  echo "==> 1/4 Deleting Kubernetes resources"
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" >/dev/null 2>&1 || true
  kubectl delete -f "$ROOT/k8s/40-ingress.yaml" --ignore-not-found --wait=true || true
  kubectl delete namespace shopnow --ignore-not-found --wait=true || true
fi

echo "==> 2/4 Destroying infra/ecs-app"
if [[ -f "$ROOT/infra/ecs-app/terraform.tfstate" ]]; then
  $TF_E destroy -auto-approve
else
  echo "    (no state, skipping)"
fi

if [[ -n "$VPC" ]]; then
  echo "==> 3/4 Waiting for load balancers in $VPC to disappear"
  for _ in $(seq 1 30); do
    n="$(aws elbv2 describe-load-balancers --region "$REGION" \
      --query "length(LoadBalancers[?VpcId=='$VPC'])" --output text)"
    [[ "$n" == "0" ]] && break
    echo "    $n left, waiting..."
    sleep 10
  done
fi

echo "==> 4/4 Destroying infra/foundation (EKS takes ~10 min)"
$TF_F destroy -auto-approve

echo "==> Done. Double-check the console: no NAT gateways, load balancers or EKS clusters."
