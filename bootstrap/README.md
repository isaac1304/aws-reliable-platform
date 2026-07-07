# bootstrap — Terraform remote state backend

Creates the **S3 bucket** (stores state) and **DynamoDB table** (locks state) that every other environment in this repo uses.

You run this **once**, before anything in `envs/`.

## Why it uses local state

This is the classic chicken-and-egg: you can't store your state in a backend that doesn't exist yet. So `bootstrap/` keeps its own small state file **locally**, and its whole job is to create the backend for everyone else.

## Run it

```bash
cd bootstrap
terraform init
terraform apply        # creates the bucket + lock table

terraform output       # prints the values you need next
```

## What you get

`terraform output` gives you three values:

```
state_bucket = "aws-reliable-platform-tfstate-<your-account-id>"
lock_table   = "aws-reliable-platform-tflock"
region       = "us-east-1"
```

## Next: wire an environment to it

In each environment (e.g. `envs/dev/`), add a backend block using those values:

```hcl
terraform {
  backend "s3" {
    bucket         = "aws-reliable-platform-tfstate-<your-account-id>"
    key            = "envs/dev/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "aws-reliable-platform-tflock"
    encrypt        = true
  }
}
```

Then `terraform init` in that environment will store its state in S3, locked by DynamoDB.

## Cost

Effectively free at this scale: S3 stores a few KB, DynamoDB is `PAY_PER_REQUEST` (billed per lock operation). Unlike EKS, **you do not need to destroy this** — leave it running so your state persists.
