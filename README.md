# AWS EKS Platform

An AWS delivery platform for a FastAPI API and its bundled React frontend. Terraform provisions the infrastructure, Jenkins turns source changes into tested and scanned container images, and Argo CD rolls out the version declared in Git. Each release ties an ECR image back to a source revision and runs database migrations before updating the workload.

[Architecture](#architecture) · [Technology stack](#technology-stack) · [Delivery pipeline](#delivery-pipeline) · [Deployment lifecycle](#deployment-lifecycle) · [Getting started](#getting-started) · [Operations](#operations)

> **Validated pod autoscaling:** In a manual functional test, the FastAPI deployment scaled from **2 to 4 pods**. The checked-in HPA targets **60% average CPU utilization** and sets two and four replicas as the lower and upper bounds.

## Architecture

```mermaid
---
config:
  theme: base
  htmlLabels: false
  themeVariables:
    background: "#f5f7fa"
    primaryColor: "#e0e8f2"
    primaryBorderColor: "#7089a5"
    primaryTextColor: "#203247"
    secondaryColor: "#dcece9"
    secondaryBorderColor: "#59847e"
    secondaryTextColor: "#203247"
    tertiaryColor: "#edf0f3"
    tertiaryBorderColor: "#8997a5"
    tertiaryTextColor: "#203247"
    clusterBkg: "#f3f5f8"
    clusterBorder: "#8997a5"
    titleColor: "#203247"
    textColor: "#203247"
    lineColor: "#637d95"
    edgeLabelBackground: "#edf1f5"
    fontSize: "15px"
  flowchart:
    htmlLabels: false
    curve: linear
    nodeSpacing: 20
    rankSpacing: 30
---
flowchart TB
    Git["GitHub · main"]
    Client["Browser / API client"]

    subgraph AWS["AWS · eu-west-1"]
        subgraph JenkinsVPC["Jenkins VPC"]
            Jenkins["Jenkins on EC2"]
        end
        ECR["Amazon ECR"]

        subgraph PlatformVPC["Platform VPC · two AZs"]
            ALB["Public ALB"]
            RDS["Private RDS PostgreSQL"]

            subgraph EKS["Amazon EKS · private workers"]
                Controller["AWS Load Balancer<br/>Controller"]
                Argo["Argo CD"]
                App["FastAPI pods<br/>React frontend"]
                Monitor["Prometheus · Grafana<br/>Alertmanager"]
            end
        end
    end

    Git -->|Source| Jenkins
    Jenkins -->|Push image| ECR
    Git -.->|Helm state| Argo
    Argo -.-> App
    Argo -.-> Monitor
    Controller -.->|Manage| ALB
    Client -->|HTTP| ALB
    ALB -->|Pod IP targets| App
    ECR -->|Image pull| App
    App -->|SQL| RDS

    classDef control fill:#e0e8f2,stroke:#7089a5,color:#203247
    classDef runtime fill:#dcece9,stroke:#59847e,color:#203247
    classDef external fill:#edf0f3,stroke:#8997a5,color:#203247
    class Jenkins,Argo,Controller control
    class ALB,App,Monitor runtime
    class Git,Client,ECR,RDS external
    style PlatformVPC fill:#ebf0f6,stroke:#7890aa
    style EKS fill:#edf5f4,stroke:#73968f
```

The EKS worker subnets use a shared NAT gateway. RDS runs in private database subnets with PostgreSQL access scoped to the EKS node security group. The application Ingress uses public ALB subnets and directs HTTP traffic to pod IPs on port 8000. The chart also creates a ClusterIP Service on port 80. [Network configuration](terraform/vpc.tf) · [Database configuration](terraform/rds.tf) · [Application values](helm/aws-eks-app/values.yaml)

## Technology stack

| Layer | Technologies | Role in the platform |
| --- | --- | --- |
| Infrastructure | Terraform, Amazon VPC, Amazon EKS 1.34, Amazon EC2 | Platform networking and managed worker nodes, with an independent Terraform root for Jenkins |
| Application and data | FastAPI, React, Alembic, Amazon RDS for PostgreSQL | API and frontend in one image, with a private PostgreSQL database and versioned schema migrations |
| Continuous integration | Jenkins, Docker Compose, pytest, Trivy, Amazon ECR | PostgreSQL-backed tests, image scanning and immutable image publication |
| GitOps and ingress | Argo CD, Helm, AWS Load Balancer Controller | Application and monitoring reconciliation from `main`, with a public HTTP entry point for the application |
| Secrets and AWS access | AWS Secrets Manager, External Secrets Operator, EKS Pod Identity | Synchronization of application, RDS and Argo CD repository credentials through Kubernetes Secrets |
| Observability and storage | kube-prometheus-stack, Prometheus, Grafana, Alertmanager, EBS CSI | Cluster monitoring and GP3-backed persistence for Prometheus and Grafana |
| Pod scaling | Metrics Server, Kubernetes HPA | CPU-based replica adjustments using the container's CPU request |

## Delivery pipeline

```mermaid
---
config:
  theme: base
  htmlLabels: false
  themeVariables:
    background: "#f5f7fa"
    primaryColor: "#e0e8f2"
    primaryBorderColor: "#7089a5"
    primaryTextColor: "#203247"
    secondaryColor: "#dcece9"
    secondaryBorderColor: "#59847e"
    secondaryTextColor: "#203247"
    tertiaryColor: "#edf0f3"
    tertiaryBorderColor: "#8997a5"
    tertiaryTextColor: "#203247"
    clusterBkg: "#f3f5f8"
    clusterBorder: "#8997a5"
    titleColor: "#203247"
    textColor: "#203247"
    lineColor: "#637d95"
    edgeLabelBackground: "#edf1f5"
    fontSize: "15px"
  flowchart:
    htmlLabels: false
    curve: linear
    nodeSpacing: 20
    rankSpacing: 30
---
flowchart LR
    Source["Push to main"]

    subgraph CI["Jenkins"]
        Checkout["Poll and check out<br/>Run backend tests"]
        Publish["Build · Trivy gate<br/>Publish image"]
        Checkout --> Publish
    end

    ECR["Amazon ECR<br/>Immutable tag"]
    Git["GitHub<br/>Helm image tag"]

    subgraph Cluster["Amazon EKS"]
        Argo["Argo CD<br/>Render Helm"]
        Workload["Application<br/>rollout"]
        Argo -.->|Sync| Workload
    end

    Source --> Checkout
    Publish --> ECR
    Publish -->|Then commit tag| Git
    Git -.-> Argo
    ECR -->|Image pull| Workload

    classDef control fill:#e0e8f2,stroke:#7089a5,color:#203247
    classDef runtime fill:#dcece9,stroke:#59847e,color:#203247
    classDef external fill:#edf0f3,stroke:#8997a5,color:#203247
    class Checkout,Publish,Argo control
    class Workload runtime
    class Source,ECR,Git external
    style Cluster fill:#edf5f4,stroke:#73968f
```

Jenkins polls `main` every two minutes with a hashed offset. Its path filter includes `application/` and `Jenkinsfile`, which keeps tag-only commits outside the intended trigger paths. The backend suite contains 58 test functions. CI uses PostgreSQL and Mailpit, applies migrations and seeds test data, runs pytest with coverage, then removes the Compose stack and its volumes. [Jenkins job](terraform-jenkins/jenkins-config/jenkins.yaml) · [Pipeline](Jenkinsfile) · [CI services](application/compose.ci.yml)

Trivy blocks publication on high or critical findings that have a fix. ECR scans on push and stores images tagged as `<12-character-commit-sha>-<build-number>`. Jenkins writes the new tag to Helm values in Git. Argo CD tracks `main` for both the application and the independent monitoring release, with automated sync, pruning and self-healing enabled. [ECR configuration](terraform/ecr.tf) · [Argo CD applications](argocd/)

## Deployment lifecycle

```mermaid
---
config:
  theme: base
  htmlLabels: false
  themeVariables:
    background: "#f5f7fa"
    primaryColor: "#e0e8f2"
    primaryBorderColor: "#7089a5"
    primaryTextColor: "#203247"
    secondaryColor: "#dcece9"
    secondaryBorderColor: "#59847e"
    secondaryTextColor: "#203247"
    tertiaryColor: "#edf0f3"
    tertiaryBorderColor: "#8997a5"
    tertiaryTextColor: "#203247"
    clusterBkg: "#f3f5f8"
    clusterBorder: "#8997a5"
    titleColor: "#203247"
    textColor: "#203247"
    lineColor: "#637d95"
    edgeLabelBackground: "#edf1f5"
    fontSize: "15px"
  flowchart:
    htmlLabels: false
    curve: linear
    nodeSpacing: 20
    rankSpacing: 30
---
flowchart TB
    AWS["AWS Secrets Manager<br/>App and RDS credentials"]

    subgraph Sync["Argo CD · sync waves"]
        Store["−2 · SecretStore"]
        Mapping["−1 · ExternalSecret"]
        Job["1 · Alembic migration hook"]
        Deploy["2 · Deployment"]
        Blocked["Rollout blocked"]
        Store --> Mapping --> Job
        Job -->|Succeeded| Deploy
        Job -->|Failed| Blocked
    end

    subgraph Runtime["Kubernetes · secrets and scaling"]
        ESO["External Secrets Operator"]
        Secret["Kubernetes Secret"]
        Metrics["Metrics Server"]
        HPA["HPA · 2–4 replicas"]
        Pods["FastAPI pods"]
        ESO -.->|Sync| Secret
        Metrics -->|CPU metrics| HPA
    end

    AWS -->|Pod Identity read| ESO
    Mapping -.->|Defines mappings| ESO
    Secret -->|Environment| Job
    Secret -->|Environment| Pods
    Deploy -.->|Manages| Pods
    HPA -.->|Scale| Deploy

    classDef control fill:#e0e8f2,stroke:#7089a5,color:#203247
    classDef runtime fill:#dcece9,stroke:#59847e,color:#203247
    classDef external fill:#edf0f3,stroke:#8997a5,color:#203247
    class Store,Mapping,Job,Deploy,ESO,Metrics,HPA control
    class Secret,Pods runtime
    class AWS,Blocked external
    style Runtime fill:#edf5f4,stroke:#73968f
```

The migration hook uses the release image and the same Secret as the application. It runs `alembic upgrade head` and creates the configured initial superuser if that account is absent. Argo CD advances to the Deployment after the Job succeeds. The HPA uses CPU metrics against the workload's 100m CPU request. EC2 worker capacity is configured separately in the managed node group. [Chart templates](helm/aws-eks-app/templates/) · [Migration entrypoint](application/backend/scripts/prestart.sh) · [EKS node group](terraform/eks.tf)

## Project structure

```text
.
├── Jenkinsfile                 # Backend tests, image build and scan, ECR push, GitOps commit
├── application/
│   ├── backend/                # FastAPI, Alembic migrations, pytest and the runtime Dockerfile
│   ├── frontend/               # React UI and Playwright tests
│   └── compose.ci.yml          # Backend test runner, PostgreSQL and Mailpit
├── terraform/                  # VPC, EKS, ECR, RDS, IAM, add-ons and storage class
├── terraform-jenkins/          # Jenkins EC2 host, networking, IAM and bootstrap configuration
├── helm/aws-eks-app/           # Workload, Service, Ingress, HPA, secret sync and migration Job
├── argocd/                     # Application registrations and Git repository credentials
├── monitoring/                 # Pinned kube-prometheus-stack dependency and overrides
└── scripts/                    # Deployment orchestration, controller install and RDS values update
```

The bundled application carries the MIT license from the Full Stack FastAPI Template. [Application license](application/LICENSE)

## Getting started

Start from the repository root. Reproducing the deployment requires AWS and GitHub configuration alongside the checked-in code.

- **Operator workstation** — AWS CLI with an authenticated AWS identity, Terraform 1.6 or newer, kubectl, Helm, Python 3, Bash and Git. The identity needs permission to manage the resources in both Terraform roots and access the resulting cluster. Set `allowed_public_ip` to the operator's public IPv4 CIDR for EKS API access.
- **AWS and GitHub** — The checked-in setup uses `eu-west-1`. Create an S3 backend bucket and use separate state keys for the two Terraform roots. For your own deployment, point both Argo CD Applications, the Argo CD repository Secret template, and Jenkins Configuration as Code at your own Git repository. Update the repository usernames where configured. Keep the deployment repository private if you prefer to keep your AWS resource identifiers out of public Git.
- **Jenkins and local tests** — EC2 user data installs Jenkins, Docker with Compose, the AWS CLI and Trivy on the build host. Docker with Compose and BuildKit is sufficient to run the backend CI locally.

### 1. Prepare AWS state and repository credentials

Before planning the platform root, create the `aws-eks-platform/argocd-github` Secrets Manager entry with the JSON key `GITHUB_PAT` for repository read access. Before planning Jenkins, create `aws-eks-platform/jenkins` with `JENKINS_ADMIN_PASSWORD` and a `GITHUB_PAT` that can check out the repo and push to `main`. The Jenkins root also expects an existing customer-managed `JenkinsECRPushPolicy` granting ECR login and push access to the intended repository. [Platform secret IAM](terraform/external-secrets.tf) · [Jenkins IAM](terraform-jenkins/iam.tf)

### 2. Provision the EKS platform

> **AWS charges apply.** Review all proposed changes before applying either Terraform root. See [Costs and cleanup](#costs-and-cleanup).

Supply your backend configuration and `TF_VAR_allowed_public_ip` before running these commands. The backend files referenced here are operator-provided.

```bash
aws sts get-caller-identity
terraform -chdir=terraform init -backend-config=/path/to/platform-backend.hcl
```

For a **new cluster**, the Kubernetes provider uses an EKS data source keyed by a literal cluster name. The EBS CSI and Metrics Server add-ons also reference that name directly. Create the VPC and EKS module first so a full plan can resolve the cluster and configure Kubernetes resources. Skip this targeted bootstrap once the cluster exists.

```bash
terraform -chdir=terraform plan -target=module.eks -out=bootstrap.tfplan
terraform -chdir=terraform apply bootstrap.tfplan
```

```bash
terraform -chdir=terraform plan -out=deploy.tfplan
terraform -chdir=terraform apply deploy.tfplan
```

Terraform creates the application secret entry `aws-eks-platform/app`. Populate it with nonempty `SECRET_KEY` and `FIRST_SUPERUSER_PASSWORD` values through Secrets Manager. RDS generates its own master credentials. In `helm/aws-eks-app/values.yaml`, replace `<RDS_ENDPOINT>` with the `rds_endpoint` Terraform output and `<RDS_SECRET_ARN>` with `rds_secret_arn`. The helper below fills in both fields from your current Terraform state. Review `env.FIRST_SUPERUSER`, `env.FRONTEND_HOST` and any mail settings for your environment. [RDS values helper](scripts/update-rds-gitops.py) · [Application settings](application/backend/app/core/config.py)

```bash
python3 scripts/update-rds-gitops.py
helm lint helm/aws-eks-app
```

### 3. Bootstrap Jenkins and publish the first image

Set `TF_VAR_allowed_ssh_cidr` and supply an SSH public key at `public_key_path` (default `~/.ssh/jenkins-ec2.pub`). The Jenkins security group exposes SSH to the configured CIDR. Use an SSH tunnel to reach Jenkins on port 8080 if you need its UI.

```bash
terraform -chdir=terraform-jenkins init -backend-config=/path/to/jenkins-backend.hcl
terraform -chdir=terraform-jenkins plan -out=jenkins.tfplan
terraform -chdir=terraform-jenkins apply jenkins.tfplan
```

Replace `<ECR_REPOSITORY_URI>` in both `Jenkinsfile` and `helm/aws-eks-app/values.yaml` with your `ecr_repository_url` Terraform output. Publish your configured files to `main` in your own deployment repository. Run the bootstrapped `AWS-EKS-Platform-CI` job to publish the first image and replace `<IMAGE_TAG>` in Helm values. Verify that the resulting tag exists in your ECR repository before registering the application. [Jenkins bootstrap](terraform-jenkins/user-data.sh) · [Job definition](terraform-jenkins/jenkins-config/jenkins.yaml)

### 4. Install controllers and register the GitOps applications

The installer waits for the application secret, sets the kubeconfig context, and installs External Secrets Operator, Argo CD and AWS Load Balancer Controller through Helm. It then waits for the Argo CD repository Secret to sync. The installer uses the current platform Terraform state for the VPC ID and resolves controller chart versions at install time. [GitOps installer](scripts/install-gitops.sh)

```bash
./scripts/install-gitops.sh
kubectl get ingressclass
kubectl apply -f argocd/application.yaml
kubectl apply -f argocd/monitoring-application.yaml
```

The Ingress expects an `alb` IngressClass. Confirm it resolves to the AWS Load Balancer Controller and configure it if the controller installation leaves it absent. The monitoring Application renders its pinned upstream Helm dependency from the chart repository and uses server-side apply. [Ingress template](helm/aws-eks-app/templates/ingress.yaml) · [Monitoring Application](argocd/monitoring-application.yaml) · [Chart dependency](monitoring/Chart.yaml)

The deployment wrapper expects initialized Terraform state and a clean, synchronized `main`. It can commit and push the generated RDS configuration. After installing the controllers, it registers both Argo CD Applications using the manifests above. [Deployment wrapper](scripts/deploy-platform.sh)

### Run backend CI locally

```bash
docker compose -p eks-ci-local -f application/compose.ci.yml up \
  --build --abort-on-container-exit --exit-code-from backend-tests
docker compose -p eks-ci-local -f application/compose.ci.yml down -v
```

The second command removes the local test stack and its volumes. For development outside CI, see the [application development guide](application/development.md).

## Operations

### Application and GitOps

```bash
aws eks update-kubeconfig --region eu-west-1 --name aws-eks-platform
kubectl get applications -n argocd
kubectl get deployment,pods,svc,ingress,hpa -n aws-eks-app
kubectl rollout status deployment/aws-eks-app -n aws-eks-app
```

Use the Ingress address to check `GET /api/v1/utils/health-check/`. The route confirms that FastAPI responds. To troubleshoot an unhealthy sync, use `kubectl describe application aws-eks-app -n argocd` and `kubectl get externalsecrets -n aws-eks-app` to check the desired revision and secret readiness. If the migration Job fails and remains present, inspect it with `kubectl logs -n aws-eks-app job/aws-eks-app-migration`. For image pull errors, compare the tag in Git with ECR and inspect pod events. If the Ingress address or ALB targets are missing, check the IngressClass, controller logs and target health.

### Pod autoscaling

The HPA targets **60% average CPU utilization** relative to the application container's **100m CPU request**. It reads resource metrics from Metrics Server and adjusts the Deployment between **2 and 4 replicas**. Worker capacity is configured separately through the EKS managed node group, with a desired size of two and bounds of one to three.

```bash
kubectl top pods -n aws-eks-app
kubectl get hpa -n aws-eks-app
kubectl describe hpa aws-eks-app -n aws-eks-app
```

### Monitoring

Prometheus collects cluster and node metrics, Grafana provides dashboards, and Alertmanager has one replica. The chart sets three days of Prometheus retention, a 10 GiB Prometheus claim and a 5 GiB Grafana claim. Both claims use the EBS CSI driver and the `gp3` StorageClass. Application-specific request instrumentation and external notification routing are outside the checked-in monitoring configuration. [Monitoring values](monitoring/values.yaml) · [Storage class](terraform/storage-class.tf)

```bash
kubectl get pods,svc,pvc -n monitoring
kubectl port-forward -n monitoring svc/aws-eks-monitoring-grafana 3000:80
```

Open `http://localhost:3000` with credentials obtained through your cluster access procedures. Grafana uses a ClusterIP Service. If a monitoring pod stays pending, check its PVC events and EBS CSI health.

## Security and operational limits

- **IAM and secrets** — External Secrets Operator, the ALB controller and the EBS CSI driver have dedicated Pod Identity roles. Jenkins uses the EC2 instance profile for ECR and reads its bootstrap credentials from Secrets Manager. The application consumes a Kubernetes Secret and runs without an automatically mounted service-account token.
- **Network boundaries** — The public EKS API endpoint is CIDR-restricted, the workers are private, and RDS is non-public with encrypted storage. The application ALB currently serves HTTP only. The Helm configuration leaves SMTP unset.
- **Database and rotation** — The workload and migration Job use the RDS-managed master credentials. External Secrets refreshes Kubernetes Secrets hourly. Because the workload consumes the values as environment variables, plan a pod restart when rotating credentials. The chart sets explicit CPU and memory requests and limits for the application container.

## Costs and cleanup

EKS, worker and Jenkins EC2 instances, RDS, the NAT gateway, ALB, EBS volumes, ECR storage and Secrets Manager can all incur AWS charges.

Review teardown for each Terraform root and for resources created outside Terraform. Back up application data and monitoring data you want to keep. RDS deletion protection is disabled and Terraform skips the final snapshot. The monitoring StorageClass has a `Delete` reclaim policy, and the ECR repository allows deletion while it contains images.

Coordinate Argo CD reconciliation before removing workloads so they stay removed. Remove the application Ingress and verify that AWS has removed its load balancer and target groups while the controller and cluster are still available. Review persistent volume and claim deletion while the CSI driver can reconcile them. Review destroy plans for both roots and account separately for Helm releases, pre-created secrets, the Jenkins ECR policy and the S3 state backend. Keep the backend available until Terraform has finished. [RDS settings](terraform/rds.tf) · [Storage class](terraform/storage-class.tf) · [ECR settings](terraform/ecr.tf)

## Future work

- Add EC2 node autoscaling to handle pods pending for lack of capacity.
- Add an ACM-backed HTTPS listener and DNS for the public application endpoint.
- Introduce a dedicated database role for the runtime, exercise restore procedures and route actionable alerts to an operator.
