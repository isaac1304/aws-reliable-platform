# bootstrap — Terraform remote state backend

Creates the **GCS bucket** that stores (and locks) the Terraform state every other environment in this repo uses.

You run this **once**, before anything in `envs/`.

## Why it uses local state

This is the classic chicken-and-egg: you can't store your state in a backend that doesn't exist yet. So `bootstrap/` keeps its own small state file **locally**, and its whole job is to create the backend for everyone else.

## Why there's no lock table

On AWS you need an S3 bucket **plus** a DynamoDB table to lock the state. On GCP the **GCS backend locks natively** — the bucket is all you need. One resource instead of two.

## Run it

```bash
cd bootstrap

# Authenticate (once per machine):
gcloud auth application-default login

terraform init
terraform apply \
  -var="project_id=YOUR_GCP_PROJECT_ID"   # creates the state bucket

terraform output                          # prints the values you need next
```

## What you get

`terraform output` gives you:

```
state_bucket = "reliable-platform-tfstate-<your-project-id>"
project_id   = "<your-project-id>"
region       = "us-central1"
```

## Next: wire an environment to it

In each environment (e.g. `envs/dev/`), add a backend block using the bucket name:

```hcl
terraform {
  backend "gcs" {
    bucket = "reliable-platform-tfstate-<your-project-id>"
    prefix = "envs/dev"
  }
}
```

Then `terraform init` in that environment will store its state in GCS, locked automatically.

## Cost

Effectively free at this scale: the bucket holds a few KB of state. Unlike GKE, **you do not need to destroy this** — leave it running so your state persists.
