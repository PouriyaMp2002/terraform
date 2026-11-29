# Terraform Workflow & Governance

**Secure, approval-driven infrastructure delivery on AWS**

---

## Overview

This hands-on DevOps project implements a controlled Terraform delivery workflow for AWS infrastructure across independent Development and Production environments.

The goal is not simply to provision EC2 instances. It is to establish a repeatable, auditable and security-conscious process for delivering infrastructure changes: from a feature branch and pull request to automated validation, planning, human approval and deployment.

Both environments share reusable Terraform modules while maintaining separate networks, state files, IAM roles and deployment approval gates. GitHub Actions authenticates to AWS through OIDC and AWS STS, without storing long-lived AWS access keys in GitHub.

### Key capabilities

| Area | Implementation |
| --- | --- |
| Infrastructure as Code | Reusable Terraform modules for networking and EC2 |
| State management | S3 remote backend, versioning, encryption and native state locking |
| Environment isolation | Independent Dev and Prod VPCs, root modules and state keys |
| Identity | GitHub OIDC federation and temporary AWS STS credentials |
| Authorization | Four dedicated Plan/Apply IAM roles and tag-based access controls |
| Continuous Integration | Terraform formatting, validation, TFLint and Checkov |
| Continuous Delivery | Automatic planning and approval-gated Apply for both environments |
| Plan integrity | Encrypted artifacts, SHA-256 verification and commit consistency checks |
| Deployment safety | No-change skipping, restricted resource actions and workflow concurrency |

## Architecture

![Terraform Workflow and Governance architecture](docs/architecture.png)

The architecture consists of three logical layers:

- **Bootstrap:** provisions the remote state bucket, GitHub OIDC provider and CI/CD IAM roles.
- **Infrastructure:** uses shared networking and EC2 modules to provision independent AWS environments.
- **Delivery:** validates proposed code and coordinates Plan, approval and Apply through GitHub Actions.

Dev and Prod share an AWS account and a remote state bucket, but use distinct resource configurations and state objects. This is logical isolation, not separate-account isolation.

### AWS infrastructure

| Component | Development | Production |
| --- | --- | --- |
| VPC | `10.10.0.0/16` | `10.20.0.0/16` |
| Private subnet | `10.10.1.0/24` | `10.20.1.0/24` |
| Compute | Amazon Linux 2023 EC2 | Amazon Linux 2023 EC2 |
| Storage | Encrypted gp3 root EBS | Encrypted gp3 root EBS |
| Network access | No public IP; restrictive security group | No public IP; restrictive security group |
| Region | `us-east-1` | `us-east-1` |
| State key | `live/dev/ec2/terraform.tfstate` | `live/prod/ec2/terraform.tfstate` |

Each environment includes a VPC, private subnet, route table and association, EC2 security group, and EC2 instance with an encrypted root volume. IMDSv2 is required. The AMI is discovered through the public AWS Systems Manager parameter for Amazon Linux 2023. The exercise deliberately provisions private infrastructure, not an internet-facing application.

## Repository structure

The project is organized into independent Terraform root modules and reusable child modules. In a monorepo, GitHub Actions workflows must live at the **repository root**, rather than inside the project directory.

```text
terraform/
├── .github/
│   └── workflows/
│       ├── terraform-ci.yml
│       ├── terraform-govrnance.yml
│       ├── terraform-plan.yml
│       └── terraform-apply.yml
└── terraform-governance/
    ├── bootstrap/
    │   ├── state/              # S3 backend provisioning
    │   └── ci-identity/        # OIDC, IAM roles and policies
    ├── modules/
    │   ├── networking/         # VPC, subnet and routing
    │   └── ec2/                # EC2, security group and EBS
    ├── live/
    │   ├── dev/ec2/            # Development root module
    │   └── prod/ec2/           # Production root module
    ├── docs/
    │   └── architecture.png
    └── README.md
```

The `live` root modules compose the shared modules using environment-specific inputs. Terraform outputs connect the networking module to the EC2 module without hard-coding resource IDs. Provider dependency lock files are committed per root module to support reproducible installations across local machines and CI runners.

## Delivery workflow

```mermaid
flowchart TD
    A[Feature branch] --> B[Pull request]
    B --> C[CI: fmt, validate, TFLint, Checkov]
    C --> D{Required checks pass?}
    D -->|No| E[Fix code]
    E --> B
    D -->|Yes| F[Merge into main]
    F --> G[Dev Plan]
    F --> H[Prod Plan]
    G --> I{Allowed changes?}
    H --> J{Allowed changes?}
    I -->|Yes| K[Encrypted Dev plan]
    J -->|Yes| L[Encrypted Prod plan]
    I -->|No changes| M[Skip Dev Apply]
    J -->|No changes| N[Skip Prod Apply]
    I -->|Prohibited action| X[Block deployment]
    J -->|Prohibited action| X
    K --> O[Development approval]
    L --> P[Production approval]
    O -->|Approved| Q[Apply saved Dev plan]
    P -->|Approved| R[Apply saved Prod plan]
    Q --> S[Dev infrastructure + state]
    R --> T[Prod infrastructure + state]
```

### 1. Pull request validation

The CI workflow runs when a pull request targeting `main` is opened or updated. It performs five checks:

| Check | Purpose |
| --- | --- |
| Terraform Format | Enforce consistent formatting |
| Terraform Validate (dev) | Validate the Development configuration |
| Terraform Validate (prod) | Validate the Production configuration |
| TFLint | Detect unused declarations and Terraform code-quality issues |
| Checkov | Detect infrastructure security misconfigurations (report-only mode) |

Validation initializes Terraform with the remote backend disabled. The CI jobs do not require AWS credentials and do not deploy infrastructure. Configure the desired checks as required status checks on the protected `main` branch.

### 2. Automatic planning

A relevant push to `main`, normally after a pull request merge, starts the delivery workflow. The workflow uses a matrix to call the same reusable workflow for Dev and Prod.

Each Plan job assumes its dedicated IAM role, initializes the environment-specific S3 backend, refreshes the relevant infrastructure information and generates a saved execution plan.

| Terraform exit code | Workflow behavior |
| --- | --- |
| `0` | No changes; skip the deployment job |
| `1` | Planning failed; stop the job |
| `2` | Changes detected; evaluate the safety policy |

The current safety policy permits no-op, read and in-place update actions. Creation, deletion and replacement are blocked as part of this project's controlled deployment scope.

### 3. Secure plan transfer and approval

When eligible changes are detected, the Plan job publishes a resource-action summary, encrypts the saved plan using GPG with AES-256, computes its SHA-256 checksum and uploads only the encrypted artifact. Artifact retention is set to one day.

The Apply job then waits for approval through the `development` or `production` GitHub environment. No separate manual Apply workflow launch is required.

Review the proposed changes before approving. The summary contains resource addresses and action types, not a complete value-level diff. For a full review, decrypt the artifact in a trusted local environment with the corresponding key and inspect it with `terraform show` using compatible Terraform and provider versions. Never publish the decrypted file.

### 4. Apply the saved plan

After approval, the deployment job:

1. Checks out the same Git commit and installs the configured Terraform version.
2. Downloads, decrypts and verifies the saved plan.
3. Authenticates with the environment-specific Apply role using OIDC.
4. Initializes the remote backend with the dependency lock file in read-only mode.
5. Checks that the planned commit is still the latest `main` commit.
6. Applies the exact saved plan and cleans up temporary files.

Dev and Prod approvals are independent. If only Dev has eligible changes, only Dev requires approval; Prod is skipped if its plan contains no changes. The workflow does not enforce promotion from Dev to Prod. A new plan is required if the saved artifact expires, the plan becomes stale or the commit check fails.

### Workflow inventory

| Workflow file | Responsibility |
| --- | --- |
| `terraform-ci.yml` | Pull request checks and security scanning |
| `terraform-govrnance.yml` | OIDC identity and authorization tests |
| `terraform-plan.yml` | Automatic delivery entry point and Dev/Prod matrix |
| `terraform-apply.yml` | Reusable environment delivery: Plan, approval and Apply |

## Security and governance

### Identity federation and separation of duties

Instead of static AWS access keys, GitHub Actions presents an OIDC token to AWS. IAM evaluates the token's audience and subject against the role trust policy. AWS STS then issues temporary credentials through `AssumeRoleWithWebIdentity`.

| GitHub environment | AWS IAM role | Required approval |
| --- | --- | --- |
| `dev-plan` | `terraform-dev-plan` | No |
| `development` | `terraform-dev-apply` | Yes |
| `prod-plan` | `terraform-prod-plan` | No |
| `production` | `terraform-prod-apply` | Yes |

The Plan roles have infrastructure read permissions and read access to the matching state object. They can also manage their corresponding lock object. Apply roles can write their matching state object and perform authorized infrastructure changes. Selected write operations are restricted by project and environment tags (ABAC).

The separation is not absolute: certain AWS read APIs, such as `ec2:Describe*`, have regional rather than resource-level scope. The role policies are scoped to this project and are not intended as general-purpose administrator roles.

### Remote state protection

The backend uses an encrypted, versioned S3 bucket with public access blocked, HTTPS-only access and Terraform lifecycle protection against accidental destruction. Native S3 locking (`use_lockfile = true`) coordinates concurrent Terraform operations on the same state.

| State key | Purpose |
| --- | --- |
| `bootstrap/state/terraform.tfstate` | Remote state backend resources |
| `bootstrap/ci-identity/terraform.tfstate` | IAM and OIDC bootstrap resources |
| `live/dev/ec2/terraform.tfstate` | Development infrastructure |
| `live/prod/ec2/terraform.tfstate` | Production infrastructure |

State locking and workflow concurrency address different risks: locking coordinates access to a state object, while GitHub Actions concurrency limits overlapping delivery runs. Neither eliminates every race or replaces a deployment review.

### GitHub controls

- Use feature branches and pull requests; protect `main` with required CI checks.
- Limit all four GitHub environments to `main`.
- Require reviewers for both Apply environments and disable administrator bypass where appropriate.
- For a solo lab, self-approval is allowed; a team deployment should require an independent reviewer.
- Store environment-specific plan encryption keys as GitHub environment secrets, not repository files.
- Pin GitHub Actions to commit SHAs and commit Terraform provider lock files.

## Getting started

### Prerequisites

- An AWS account and locally configured AWS credentials authorized to bootstrap and provision the lab.
- Terraform `>= 1.10.0, < 2.0.0` and AWS provider `~> 6.0`.
- Git, AWS CLI and GitHub Actions enabled in your repository.
- GitHub environment protection features available for your repository and subscription.
- GPG for reviewing encrypted saved plans; OpenSSL for generating keys.

> [!IMPORTANT]
> This project can create billable AWS resources. Review your AWS budget before provisioning. Replace account-specific backend values, OIDC subjects and configuration inputs with your own. Do not copy another account's credentials, state or encryption keys.

### 1. Bootstrap the state backend

From the `terraform-governance` project directory, configure `bootstrap/state` for your AWS account and region. On a fresh installation, temporarily remove the S3 backend block from that root module so the bucket can be created with local state first.

```bash
aws sts get-caller-identity
terraform -chdir=bootstrap/state init
terraform -chdir=bootstrap/state plan
terraform -chdir=bootstrap/state apply
terraform -chdir=bootstrap/state output -raw state_bucket_name
```

Restore the S3 backend block using the newly created bucket and run:

```bash
terraform -chdir=bootstrap/state init -migrate-state
```

Confirm the migration before proceeding. Configure the matching bucket and region in each of the other root modules' backend files. Never migrate unrelated state into an existing bucket path.

### 2. Bootstrap CI identity

In `bootstrap/ci-identity`, configure `state_bucket_name`, `aws_region`, `project_name` and `github_subject_prefix`. The subject prefix must match the actual OIDC claim issued for your GitHub repository. Depending on the repository, this can be the traditional repository subject or an immutable subject with numeric IDs.

```text
repo:OWNER/REPOSITORY
repo:OWNER@OWNER_ID/REPOSITORY@REPOSITORY_ID
```

The trust policies append the matching `:environment:ENVIRONMENT_NAME` and require the AWS STS audience. Verify the actual claim rather than assuming a format. If the AWS account already has a GitHub OIDC provider, coordinate reuse or import instead of attempting to create a duplicate.

```bash
terraform -chdir=bootstrap/ci-identity init
terraform -chdir=bootstrap/ci-identity plan
terraform -chdir=bootstrap/ci-identity apply
```

### 3. Provision the initial Dev and Prod infrastructure

Set the environment-specific inputs in `live/dev/ec2` and `live/prod/ec2` (including region, project name, CIDRs, instance type and volume size). Bootstrap both environments locally with appropriate AWS permissions, because the current delivery safety gate intentionally blocks resource creation.

```bash
terraform -chdir=live/dev/ec2 init
terraform -chdir=live/dev/ec2 plan
terraform -chdir=live/dev/ec2 apply

terraform -chdir=live/prod/ec2 init
terraform -chdir=live/prod/ec2 plan
terraform -chdir=live/prod/ec2 apply
```

Review each plan before confirming. Do not run these commands against unrelated or existing infrastructure without first verifying the backend and state ownership.

### 4. Configure GitHub Actions

In **Settings → Secrets and variables → Actions → Variables**, define:

| Repository variable | Value |
| --- | --- |
| `AWS_ACCOUNT_ID` | Your AWS account ID |
| `AWS_REGION` | Your deployment region |
| `TF_VERSION` | The exact Terraform version used by the project |
| `TF_STATE_BUCKET` | Your state bucket name (used by the authorization test) |

Create the four environments listed in the identity federation table. Restrict each to `main` and enable required reviewers on `development` and `production` only.

Generate two independent plan encryption keys by running the following command twice:

```bash
openssl rand -hex 32
```

Store the keys as environment secrets named `TF_PLAN_ENCRYPTION_KEY`:

| Environment | Secret value |
| --- | --- |
| `dev-plan` | Dev key |
| `development` | Same Dev key |
| `prod-plan` | Prod key |
| `production` | Same Prod key |

Keep the two keys distinct and out of Git. Environment secrets belong to the jobs referencing those environments; do not replace them with a shared repository-wide key.

### 5. Deliver an infrastructure change

Create a feature branch and make a small, approved in-place change (for example, updating the `LockTest` EC2 tag).

```bash
git switch main
git pull origin main
git switch -c feature/update-ec2-tag
# Edit the appropriate Terraform configuration.
git add <changed-files>
git commit -m "feat: update EC2 configuration"
git push -u origin HEAD
```

Open a pull request targeting `main`. Review the CI results and merge when the required checks pass. The delivery workflow automatically generates the Dev and Prod plans. Review each plan with eligible changes and select **Review deployments → Approve and deploy**. Verify the resulting resource configuration in AWS and confirm that a subsequent plan reports no pending changes.

## Testing and verification

The project was exercised through practical failure and success scenarios during development:

| Scenario | Verification |
| --- | --- |
| Remote state locking | Tested concurrent Terraform operations on the same state |
| OIDC authentication | Tested successful role assumption for the four CI roles |
| State access isolation | Tested authorized state reads and denied cross-environment state access |
| Pull request validation | Deliberately introduced an undeclared variable and observed CI failure |
| Linting | Deliberately added an unused variable and observed TFLint reject it |
| Deployment safety | Observed a proposed EC2 replacement blocked before Apply |
| Development updates | Verified an EC2 tag update through the delivery practice |
| Production approval | Exercised the manual deployment approval flow |
| Approval-based delivery | Completed the transition to automatically triggered, approval-gated deployment |

The governance test workflow also checks EC2 read access and tag authorization using AWS dry-run requests. These exercises demonstrate selected permissions and failure modes; they are not a complete security audit or exhaustive IAM test suite.

## Challenges

| Challenge | Resolution / engineering lesson |
| --- | --- |
| Windows and Linux provider checksum mismatch | Commit provider lock files with appropriate platform checksums; use read-only lock files in CI. |
| OIDC trust policy mismatch | Match the exact GitHub repository subject, audience and environment claims. |
| Unused Terraform input | Use linting alongside syntax and configuration validation. |
| Unexpected EC2 replacement | Inspect planned resource actions rather than assuming valid code is safe to deploy. |
| Dynamic AMI updates | Use lifecycle handling to avoid accidental replacements in the lab; explicitly managed image upgrades are preferable for production. |
| EBS volume reduction | Existing EBS volumes cannot be shrunk in place; keep the desired volume size compatible with the resource. |
| Missing plan encryption key | Configure matching secrets in the corresponding Plan and Apply environments. |
| Manual workflow friction | Coordinate Plan and Apply in one delivery run, keeping human approval between them. |

## Limitations and future improvements

This repository is a production-inspired project, we can modify the resources to use in production environment. 

- Dev and Prod share one AWS account. Separate accounts would provide stronger isolation.
- Checkov currently reports findings in soft-fail mode; findings must be reviewed before enforcing strict policies.
- IAM permissions have been tested for selected operations, not for every possible infrastructure change.
- The deployment safety gate intentionally blocks all resource creation, deletion and replacement. More granular policies would be needed for general infrastructure provisioning.
- The latest-commit check reduces stale deployment risk but is not atomic; saved plans can also become stale when state changes.
- Branch protection must be configured and verified in GitHub; YAML alone cannot enforce it.
- Monitoring, scheduled drift detection, cost controls and automated disaster recovery are future extensions.

The same delivery foundation can be extended to EKS, RDS, ECS and other AWS services by adding modules, appropriately scoped IAM policies, state boundaries and dependency-aware delivery jobs.

## Cleanup and cost management

Disable the delivery workflow and cancel pending approvals before cleanup. Ensure no Apply is in progress. Back up the four state files securely outside the repository and confirm the AWS account and backend paths.

Review a destroy plan for each environment and remove resources in this order:

```text
Development → Production → CI identity → S3 state backend
```

```bash
terraform -chdir=live/dev/ec2 plan -destroy
terraform -chdir=live/dev/ec2 destroy
terraform -chdir=live/prod/ec2 plan -destroy
terraform -chdir=live/prod/ec2 destroy
terraform -chdir=bootstrap/ci-identity plan -destroy
terraform -chdir=bootstrap/ci-identity destroy
```

Only destroy shared identity or backend resources if no other projects depend on them. To remove the S3 backend itself, first migrate its own state to a local backend and verify it, then empty all object versions and delete markers from the dedicated bucket, remove `prevent_destroy` locally, and review the final destroy plan before execution. Preserve the protected configuration in Git.

Check AWS for remaining volumes, snapshots, public IPs and other billable resources. Stopping EC2 alone does not remove EBS storage charges. Do not commit state files, state backups, decrypted plans or credentials.
