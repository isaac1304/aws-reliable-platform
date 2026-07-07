# aws-reliable-platform

A production-style platform on **AWS**, built from scratch with **Terraform** and **Kubernetes (EKS)** — designed, owned, and reasoned about end to end.

> **What this is in one line:** a small multi-service app running on AWS EKS, provisioned by Terraform, shipped through CI/CD, and made observable with SLOs — the kind of platform an SRE actually owns.

---

## Why this exists

Most infra portfolios show *tools being used*. This one shows *decisions being made*: why EKS over ECS, why DynamoDB over Firestore, why these SLOs. Every choice is documented in [Design decisions](#design-decisions--trade-offs) so it can be defended on a whiteboard, not just run.

---

## Architecture

```
                    Internet
                       │
                    ┌──▼──┐
                    │ ALB │   (AWS Load Balancer Controller)
                    └──┬──┘
                       │  Ingress
        ┌──────────────▼───────────────┐
        │            EKS               │   managed node group
        │   ┌────────────────────┐     │
        │   │ relacion-service   │     │   Kotlin/Ktor API
        │   │  (probes, HPA)     │     │   → reads/writes DynamoDB
        │   └─────────┬──────────┘     │
        │   ┌─────────▼──────────┐     │
        │   │      seeder        │     │   data worker
        │   └────────────────────┘     │
        │                              │
        │   Prometheus + Grafana       │   golden-signal dashboards
        │   OpenTelemetry → traces     │
        └──────────────────────────────┘
                       │
              ┌────────▼─────────┐
              │  DynamoDB · ECR  │
              └──────────────────┘

Terraform state → S3 (storage) + DynamoDB (lock)
```

**Services deployed** (from the personal `mascotas` ecosystem):
- **`relacion-service`** — Kotlin/Ktor REST API (the core service).
- **`seeder`** — data-loading worker.

---

## Repository structure

```
aws-reliable-platform/
├── bootstrap/        # One-time: creates the Terraform backend (S3 bucket + DynamoDB lock table)
├── modules/          # Reusable Terraform building blocks
│   ├── network/      #   VPC, public/private subnets, NAT, internet gateway
│   ├── eks/          #   EKS cluster + node group + OIDC (for IRSA)
│   ├── ecr/          #   Container registries for each service
│   └── addons/       #   ALB controller, metrics-server, Prometheus stack
├── envs/
│   └── dev/          # The dev environment — wires the modules together
├── apps/             # Kubernetes manifests / Helm charts per service
│   ├── relacion-service/
│   └── seeder/
└── docs/             # Architecture notes, SLO definitions, trade-off write-ups
```

**The idea:** `modules/` are the Lego bricks. `envs/dev/` snaps them together for one environment. To add `staging` later, you copy `envs/dev/` and change a few variables — no duplicated resource code.

---

## Prerequisites

| Tool | Why |
|------|-----|
| [Terraform](https://developer.hashicorp.com/terraform/downloads) ≥ 1.6 | Provisions all AWS infrastructure |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | Authenticates to your AWS account |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | Talks to the EKS cluster |
| [Helm](https://helm.sh/docs/intro/install/) | Installs the app and add-ons |
| An AWS account | With an IAM user/role that can create VPC, EKS, IAM, ECR |

Authenticate before anything else:

```bash
aws configure          # or: export AWS_PROFILE=your-profile
aws sts get-caller-identity   # confirms you're logged in
```

> 🔒 **Credentials never live in this repo.** Terraform reads them from the AWS CLI, and pods get permissions through **IRSA** (IAM Roles for Service Accounts) — no long-lived keys anywhere.

---

## Quickstart

```bash
# 1. One-time: create the remote state backend (S3 + DynamoDB)
cd bootstrap
terraform init
terraform apply

# 2. Deploy the dev environment (network → EKS → ECR → add-ons)
cd ../envs/dev
terraform init
terraform plan      # review what will be created
terraform apply

# 3. Connect kubectl to the new cluster
aws eks update-kubeconfig --name aws-reliable-platform-dev --region us-east-1

# 4. Deploy the apps
helm upgrade --install relacion-service ../../apps/relacion-service

# 5. IMPORTANT: tear it down when you're done for the day (see Cost below)
cd ../envs/dev
terraform destroy
```

---

## 💸 Cost — read this

This is **not** a free-tier project. To avoid surprise bills:

- **The EKS control plane costs ~$0.10/hour even while idle** → run `terraform destroy` at the end of each session.
- Node group is intentionally small (`t3.small` × 2).
- NAT Gateway is billed hourly → `dev` uses a single NAT to keep costs down.
- **Set an AWS Budget alert (~$20–30) on day one** before applying anything.

---

## Design decisions & trade-offs

*The heart of this repo. Each row is a choice made on purpose, with what it costs.*

| Decision | Chosen | Why (and what I traded) |
|----------|--------|--------------------------|
| Container orchestration | **EKS** | I run Kubernetes and hold a CKA; managed control plane vs the ops burden of self-managed. Traded ECS's simplicity/lower cost for portability + K8s ecosystem. |
| Data store | **DynamoDB** (migrated from Firestore) | Native AWS IAM/IRSA, no Google SDK. Traded Firestore's realtime + flexible queries for a redesigned access pattern. *(This migration is the core design exercise — see [`docs/`](docs/).)* |
| Terraform layout | **Modules + per-env folders** | Reusable, no copy-pasted resources. Traded a bit of upfront structure for clean multi-env scaling. |
| Terraform state | **S3 + DynamoDB lock** | Shared, locked, recoverable state. Traded local-state simplicity for team-safe collaboration. |
| Pod permissions | **IRSA** | No long-lived credentials in the cluster. Traded setup complexity for real security. |
| Release strategy | *(TBD — rolling vs canary vs blue-green)* | To be documented once CI/CD lands. |

---

## Reliability (SLOs)

Once observability is in place, target SLOs live in [`docs/SLO.md`](docs/):

- **Availability:** 99.5% (rolling 30 days)
- **Latency:** p99 < 300 ms
- **Error budget:** burn-rate alert wired to fire before the budget is exhausted

Dashboards cover the four **golden signals**: latency, traffic, errors, saturation.

---

## Status / roadmap

This repo is built in phases (see the execution plan). Current state:

- [x] Repo scaffold + structure
- [ ] Dockerfiles rewritten (multi-stage, non-root) for both services
- [ ] Firestore → DynamoDB migration
- [ ] Terraform: network + EKS + ECR modules
- [ ] Kubernetes manifests + Helm chart (probes, HPA, limits)
- [ ] CI/CD (build → ECR → Helm)
- [ ] Observability: Prometheus + Grafana + OpenTelemetry
- [ ] SLOs + error-budget alerting
- [ ] Trade-off write-ups in `docs/`

---

*Built as a hands-on SRE/DevOps capstone: design it, own it, and be able to explain every line.*
