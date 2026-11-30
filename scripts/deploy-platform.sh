
#!/usr/bin/env bash
set -euo pipefail

# Always run from the repository root
cd "$(dirname "$0")/.."

REGION="eu-west-1"
CLUSTER_NAME="aws-eks-platform"

echo "=== Checking prerequisites ==="

for cmd in aws terraform kubectl helm python3 git; do
  command -v "$cmd" >/dev/null || {
    echo "ERROR: $cmd is not installed"
    exit 1
  }
done

# Avoid accidentally including unrelated changes
if [[ -n "$(git status --porcelain)" ]]; then
  echo "ERROR: Commit your existing changes before deployment."
  exit 1
fi

if [[ "$(git branch --show-current)" != "main" ]]; then
  echo "ERROR: Switch to the main branch first."
  exit 1
fi

git fetch origin main

if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
  echo "ERROR: Synchronize main with origin/main first."
  exit 1
fi

echo "=== Checking AWS identity ==="
aws sts get-caller-identity --query Arn --output text

echo "=== Planning AWS infrastructure ==="

terraform -chdir=terraform plan -out=deploy.tfplan

echo
echo "WARNING: This deployment creates billable AWS resources."
read -r -p "Apply this Terraform plan? [yes/NO]: " CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
  echo "Deployment cancelled."
  exit 0
fi

echo "=== Creating AWS infrastructure ==="

terraform -chdir=terraform apply deploy.tfplan

echo "=== Updating RDS configuration in Helm ==="

python3 scripts/update-rds-gitops.py

echo "=== Validating Helm chart ==="

helm lint helm/aws-eks-app

echo "=== Publishing GitOps configuration ==="

git add helm/aws-eks-app/values.yaml

if ! git diff --cached --quiet; then
  git commit -m "chore(gitops): update RDS configuration"
  git push origin main
else
  echo "Helm configuration already up to date."
fi

echo "=== Installing GitOps components ==="

./scripts/install-gitops.sh

echo "=== Deploying Argo CD Application ==="

kubectl apply -f argocd/application.yaml

echo "=== Registering monitoring application ==="
kubectl apply -f argocd/monitoring-application.yaml

echo "=== Deployment submitted to Argo CD ==="

kubectl get applications -n argocd
