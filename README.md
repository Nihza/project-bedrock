# Project Bedrock

Project Bedrock is an AWS-based deployment of the Online Boutique microservices application. It uses Terraform for infrastructure provisioning, Amazon EKS for container orchestration, Amazon ECR for container images, GitHub Actions for CI/CD, and Amazon ElastiCache Redis for cart storage.

## Architecture

![Project Bedrock AWS Infrastructure Architecture](architecture.png)

The infrastructure is deployed in an AWS VPC across two Availability Zones (`us-east-1a` and `us-east-1b`).

**Network architecture**

- VPC CIDR: `10.0.0.0/16`
- Two public subnets:
  - `10.0.1.0/24` in `us-east-1a`
  - `10.0.2.0/24` in `us-east-1b`
- Two private subnets:
  - `10.0.11.0/24` in `us-east-1a`
  - `10.0.12.0/24` in `us-east-1b`
- An Internet Gateway provides internet connectivity to public subnets.
- A NAT Gateway in the first public subnet provides outbound internet access to private resources.
- An internet-facing Application Load Balancer routes external HTTP traffic to the Online Boutique frontend.

**Compute and application**

- Amazon EKS cluster: `project-bedrock-cluster`
- Kubernetes version: `1.37`
- Managed node group using three `t3.medium` worker nodes (desired capacity).
- Worker nodes run in private subnets.
- The application consists of 11 microservices.
- Amazon ECR stores the container images for all 11 services.

**Data and security**

- Amazon ElastiCache Redis provides cart-service storage on port `6379`.
- AWS Secrets Manager stores the Redis connection string.
- The AWS Load Balancer Controller uses EKS Pod Identity.
- EKS worker node volumes use encrypted GP3 storage.
- EC2 instance metadata requires IMDSv2.
- GitHub Actions authenticates to AWS using OpenID Connect (OIDC), avoiding long-lived AWS credentials in GitHub.
- A private EC2 self-hosted GitHub Actions runner is managed through AWS Systems Manager.

## Prerequisites

Install and configure the following tools:

- AWS CLI
- Terraform `>= 1.5.0`
- kubectl
- Helm
- Docker
- Git

You also need:

- An AWS account with the permissions required to provision the infrastructure.
- An AWS CLI profile configured for Terraform administration.
- A GitHub repository containing the application source code and workflows.
- GitHub repository variables configured for the AWS role ARN, ECR repository prefix and EKS cluster name.
- The GitHub Actions OIDC provider and IAM role configured in AWS.

The deployment uses AWS region `us-east-1`.

## Rehearsal on the AWS Emulator

The repository includes an emulator-specific Terraform provider configuration.

The emulator configuration uses:

- Endpoint: `https://127.0.0.1:9297`
- Emulator credentials: `~/.aws/emulator/9297/emulator_credentials`
- Emulator CA certificate: `~/.aws/emulator/9297/ca.pem`
- Emulator variables: `terraform/emulator.tfvars`
- Local Terraform state: `terraform/emulator.tfstate`

The emulator configuration must use local state rather than the production S3 backend.

From the repository root, temporarily switch the backend configuration:

```bash
cd terraform

mv backend.tf backend.aws.tf.disabled
mv emulator_override.tf.disabled emulator_override.tf

terraform init -reconfigure
terraform validate
terraform plan -var-file=emulator.tfvars
```

Apply the emulator configuration when the plan is correct:

```bash
terraform apply -var-file=emulator.tfvars
```

After the rehearsal, destroy emulator resources if required:

```bash
terraform destroy -var-file=emulator.tfvars
```

Restore the production backend configuration:

```bash
mv emulator_override.tf emulator_override.tf.disabled
mv backend.aws.tf.disabled backend.tf

terraform init -reconfigure
```

**Important:** Do not run the emulator rehearsal against the production S3 state. Keep the emulator and AWS state files separate.

## Deploy

### 1. Provision AWS infrastructure

From the repository root:

```bash
cd terraform
terraform init
terraform validate
terraform plan
```

Review the plan before applying:

```bash
terraform apply
```

Terraform provisions the VPC, networking, EKS cluster, managed node group, ECR repositories, ElastiCache Redis, Secrets Manager secret, IAM roles, GitHub Actions OIDC integration, self-hosted runner and AWS budget.

### 2. Configure kubectl

```bash
aws eks update-kubeconfig \
  --name project-bedrock-cluster \
  --region us-east-1 \
  --profile terraform-admin
```

Verify cluster connectivity:

```bash
kubectl get nodes
```

### 3. Deploy the application

The GitHub Actions deployment workflow builds and pushes the 11 microservice images to ECR, then deploys Online Boutique to EKS using Helm.

The deployment workflow can be triggered by changes to the application source, Helm configuration or Kubernetes manifests, or manually through GitHub Actions.

### 4. Verify the application

Check the application pods:

```bash
kubectl get pods -n online-boutique
```

Check the ingress:

```bash
kubectl get ingress -n online-boutique
```

Retrieve the application load balancer hostname from the ingress address and open it using HTTP.

## Pipeline

Project Bedrock uses GitHub Actions for infrastructure CI/CD and application deployment.

**Infrastructure workflow — `.github/workflows/terraform.yml`**

- Runs Terraform formatting checks.
- Initializes and validates Terraform.
- Generates Terraform plans for pull requests.
- Uses GitHub Actions OIDC to authenticate with AWS.
- Applies infrastructure changes to the main branch after the required production environment approval.

**Application workflow — `.github/workflows/deploy.yml`**

- Builds Docker images for all 11 Online Boutique microservices.
- Builds images for the `linux/amd64` platform.
- Pushes versioned images to Amazon ECR using the Git commit SHA.
- Uses a private EC2 self-hosted runner to deploy to EKS.
- Retrieves the Redis connection string from AWS Secrets Manager.
- Deploys the application using Helm.
- Applies the Kubernetes ingress manifest.
- Waits for the Application Load Balancer and validates the application health endpoint.

**Authentication and security**

GitHub Actions uses OIDC federation to assume the `bedrock-github-actions` IAM role. No long-lived AWS access keys are required in the GitHub Actions workflows.

## Teardown

Teardown should be performed in the following order to avoid leaving billable resources behind.

### 1. Remove the Kubernetes ingress

```bash
kubectl delete -f k8s/ingress.yaml
```

Wait for the associated Application Load Balancer to be deleted before continuing.

### 2. Remove Helm releases

```bash
helm uninstall kps -n monitoring
helm uninstall onlineboutique -n online-boutique
helm uninstall aws-load-balancer-controller -n kube-system
```

### 3. Destroy Terraform-managed infrastructure

From the Terraform directory:

```bash
cd terraform
terraform plan -destroy
```

Review the destruction plan before proceeding:

```bash
terraform destroy
```

### 4. Check for remaining resources

After Terraform destruction, verify that no billable resources remain, including:

- Elastic IP addresses
- Load balancers
- EC2 instances
- EKS resources
- ElastiCache resources
- ECR repositories and stored images
- S3 state bucket and its contents

Retain the Terraform state and evidence required for assessment until the grading process is complete. Remove remaining resources only when they are no longer required.
