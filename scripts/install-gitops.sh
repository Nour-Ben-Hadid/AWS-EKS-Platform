
#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="aws-eks-platform"
REGION="eu-west-1"

echo "=== Waiting for FastAPI application secrets ==="
echo "Populate SECRET_KEY and FIRST_SUPERUSER_PASSWORD in AWS Secrets Manager."
echo "Secret: aws-eks-platform/app"

while true; do
  SECRET_JSON=$(aws secretsmanager get-secret-value \
    --secret-id aws-eks-platform/app \
    --region "$REGION" \
    --query SecretString \
    --output text 2>/dev/null) || SECRET_JSON=""

  if printf '%s' "$SECRET_JSON" | python3 -c '
import json
import sys

try:
    secrets = json.load(sys.stdin)
    required = ("SECRET_KEY", "FIRST_SUPERUSER_PASSWORD")
    valid = (
        isinstance(secrets, dict)
        and all(
            isinstance(secrets.get(key), str)
            and secrets[key].strip()
            for key in required
        )
    )
except (ValueError, TypeError):
    valid = False

sys.exit(0 if valid else 1)
  '; then
    echo "Application secrets verified. Continuing deployment."
    break
  fi

  echo "Waiting for application secrets... Checking again in 15 seconds."
  sleep 15
done

echo "=== Connecting kubectl to EKS ==="

aws eks update-kubeconfig \
  --region "$REGION" \
  --name "$CLUSTER_NAME"

# Prevent accidental installation on another cluster
CURRENT_CLUSTER=$(kubectl config view --minify \
  -o jsonpath='{.contexts[0].context.cluster}')

if [[ "$CURRENT_CLUSTER" != *"$CLUSTER_NAME" ]]; then
  echo "ERROR: Wrong Kubernetes cluster"
  exit 1
fi

echo "=== Adding Helm repositories ==="

helm repo add external-secrets \
  https://charts.external-secrets.io \
  --force-update

helm repo add argo \
  https://argoproj.github.io/argo-helm \
  --force-update

helm repo add eks https://aws.github.io/eks-charts --force-update

helm repo update

echo "=== Installing External Secrets Operator ==="

helm upgrade --install external-secrets \
  external-secrets/external-secrets \
  --namespace external-secrets \
  --create-namespace \
  --set installCRDs=true \
  --set serviceAccount.name=external-secrets \
  --wait --timeout 10m

echo "=== Installing Argo CD ==="

helm upgrade --install argocd \
  argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  --wait --timeout 10m

echo "Installing AWS Load Balancer Controller..."

VPC_ID=$(terraform -chdir=terraform output -raw vpc_id)

helm upgrade --install aws-load-balancer-controller \
  eks/aws-load-balancer-controller \
  --namespace kube-system \
  --set clusterName="$CLUSTER_NAME" \
  --set region="$REGION" \
  --set vpcId="$VPC_ID" \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --wait --timeout 10m

kubectl rollout status deployment/aws-load-balancer-controller \
  -n kube-system --timeout=300s

echo "=== Configuring Argo CD repository credentials ==="

kubectl apply -f argocd/secret-store.yaml
kubectl apply -f argocd/external-secret.yaml

echo "=== Waiting for GitHub credentials ==="

kubectl wait \
  --namespace argocd \
  --for=condition=Ready \
  externalsecret/argocd-github-credentials \
  --timeout=180s

echo "=== GitOps prerequisites installed ==="

kubectl get pods -n external-secrets
kubectl get pods -n argocd
