# gcp-reliable-platform

A production-style platform on **Google Cloud**, built from scratch with **Terraform** and **Kubernetes (GKE)** — designed, owned, and reasoned about end to end.

> **What this is in one line:** a small multi-service app running on GKE, provisioned by Terraform, shipped through CI/CD, and made observable with SLOs — the kind of platform an SRE actually owns.

---

## Why this exists

Most infra portfolios show *tools being used*. This one shows *decisions being made*: why GKE over Cloud Run, why Workload Identity over service-account keys, why these SLOs. Every choice is documented in [Design decisions](#design-decisions--trade-offs) so it can be defended on a whiteboard, not just run.

The app itself (`mascotas`) stays alive on Firebase as a product — that's the right home for a mobile app. **This repo is the platform, not the product:** it takes the same backend services and runs them the way an SRE owns infrastructure — on Kubernetes, behind IaC, with observability and error budgets. The goal is to master the infra layer that a BaaS deliberately hides.

---

## Architecture

```
                    Internet
                       │
                 ┌─────▼─────┐
                 │  Ingress  │   (GKE Ingress / Gateway API + managed cert)
                 └─────┬─────┘
        ┌──────────────▼───────────────┐
        │            GKE               │   Standard cluster, own node pool
        │   ┌────────────────────┐     │
        │   │ relacion-service   │     │   Kotlin/Ktor API
        │   │  (probes, HPA)     │     │   → reads/writes Firestore
        │   └─────────┬──────────┘     │
        │   ┌─────────▼──────────┐     │
        │   │      seeder        │     │   data worker
        │   └────────────────────┘     │
        │                              │
        │   Managed Prometheus         │   golden-signal dashboards
        │   OpenTelemetry → Cloud Trace│
        └──────────────┬───────────────┘
                       │  Workload Identity (pods → GSA, no keys)
              ┌────────▼──────────────────┐
              │  Firestore · Artifact Reg │
              └───────────────────────────┘

Terraform state → GCS bucket (stores + locks state natively)
```

**Services deployed** (from the personal `mascotas` ecosystem):
- **`relacion-service`** — Kotlin/Ktor REST API (the core service), talks to Firestore.
- **`seeder`** — TypeScript/Node data-loading worker.

---

## Repository structure

```
gcp-reliable-platform/
├── bootstrap/               # One-time: creates the Terraform backend (GCS bucket)
├── modules/                 # Reusable Terraform building blocks
│   ├── network/             #   VPC, subnets (+ secondary ranges for pods/services), Cloud NAT
│   ├── gke/                 #   GKE cluster + node pool + Workload Identity
│   ├── artifact-registry/   #   Container registries for each service
│   └── addons/              #   Ingress, Managed Prometheus, metrics
├── envs/
│   └── dev/                 # The dev environment — wires the modules together
├── apps/                    # Kubernetes manifests / Helm charts per service
│   ├── relacion-service/
│   └── seeder/
└── docs/                    # Architecture notes, SLO definitions, trade-off write-ups
```

**The idea:** `modules/` are the Lego bricks. `envs/dev/` snaps them together for one environment. To add `staging` later, you copy `envs/dev/` and change a few variables — no duplicated resource code.

---

## Prerequisites

| Tool | Why |
|------|-----|
| [Terraform](https://developer.hashicorp.com/terraform/downloads) ≥ 1.6 | Provisions all GCP infrastructure |
| [gcloud CLI](https://cloud.google.com/sdk/docs/install) | Authenticates to your GCP project |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | Talks to the GKE cluster |
| [Helm](https://helm.sh/docs/intro/install/) | Installs the app and add-ons |
| A GCP project | With billing enabled and the GKE, Artifact Registry, and Firestore APIs available |

Authenticate before anything else:

```bash
gcloud auth login
gcloud auth application-default login      # credentials Terraform reads
gcloud config set project YOUR_PROJECT_ID
```

> 🔒 **Credentials never live in this repo.** Terraform reads them from the gcloud CLI, and pods get permissions through **Workload Identity** (Kubernetes SA → Google SA) — no long-lived service-account keys anywhere.

---

## Quickstart

```bash
# 1. One-time: create the remote state backend (GCS bucket)
cd bootstrap
terraform init
terraform apply -var="project_id=YOUR_PROJECT_ID"

# 2. Deploy the dev environment (network → GKE → Artifact Registry → add-ons)
cd ../envs/dev
terraform init
terraform plan      # review what will be created
terraform apply

# 3. Connect kubectl to the new cluster
gcloud container clusters get-credentials reliable-platform-dev --region us-central1

# 4. Deploy the apps
helm upgrade --install relacion-service ../../apps/relacion-service

# 5. IMPORTANT: tear it down when you're done for the day (see Cost below)
cd ../envs/dev
terraform destroy
```

---

## 💸 Cost — read this

This is **not** an always-free project. To avoid surprise bills:

- **GKE Standard charges a ~$0.10/hour management fee per cluster** (the first zonal/Autopilot cluster per billing account is fee-free, but a regional cluster is not) → run `terraform destroy` at the end of each session.
- Node pool is intentionally small (`e2-small` × 2).
- Cloud NAT is billed hourly → `dev` uses a single NAT to keep costs down.
- Firestore stays in its own free/low-tier usage — the platform reuses it, it isn't re-provisioned per session.
- **Set a GCP Budget alert (~$20–30) on day one** before applying anything.

---

## Design decisions & trade-offs

*The heart of this repo. Each row is a choice made on purpose, with what it costs.*

| Decision | Chosen | Why (and what I traded) |
|----------|--------|--------------------------|
| Container orchestration | **GKE Standard** | I run Kubernetes and hold a CKA; managed control plane with a node pool I actually configure. Traded Cloud Run's simplicity/lower cost for the infra ownership this project is meant to prove — Cloud Run would hide the layer I want to demonstrate. |
| Data store | **Firestore (unchanged)** | The app keeps its native store; the platform reuses it via Workload Identity. Traded a DB-migration exercise for realism — you don't rewrite a working data layer just to change clouds. |
| Cloud choice | **GCP** | The backend is already Firebase-native, so GCP is the honest, lower-risk home. The infra-ownership story is carried by Kubernetes + IaC + SRE, not by the vendor. |
| Terraform layout | **Modules + per-env folders** | Reusable, no copy-pasted resources. Traded a bit of upfront structure for clean multi-env scaling. |
| Terraform state | **GCS bucket** | Shared, locked, recoverable state — GCS locks natively, so no separate lock table. Traded local-state simplicity for team-safe collaboration. |
| Pod permissions | **Workload Identity** | No long-lived SA keys in the cluster. Traded setup complexity for real security. |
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
- [x] Pivot to GCP (bootstrap → GCS, modules → GKE / Artifact Registry)
- [ ] Dockerfiles rewritten (multi-stage, non-root) for both services
- [ ] Terraform: network + GKE + Artifact Registry modules
- [ ] Workload Identity wiring (pods → Firestore, no keys)
- [ ] Kubernetes manifests + Helm chart (probes, HPA, limits)
- [ ] CI/CD (build → Artifact Registry → Helm)
- [ ] Observability: Managed Prometheus + Grafana + OpenTelemetry
- [ ] SLOs + error-budget alerting
- [ ] Trade-off write-ups in `docs/`

---

*Built as a hands-on SRE/DevOps capstone: design it, own it, and be able to explain every line.*
