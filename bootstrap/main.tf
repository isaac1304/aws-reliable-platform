provider "aws" {
  region = var.region
}

# Current AWS account ID — used to make the bucket name globally unique
# (S3 bucket names must be unique across ALL of AWS, not just your account).
data "aws_caller_identity" "current" {}

locals {
  bucket_name = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"
  table_name  = "${var.project}-tflock"

  tags = {
    Project   = var.project
    ManagedBy = "terraform"
    Component = "bootstrap"
  }
}

# ---------------------------------------------------------------------------
# S3 bucket: stores the Terraform state files for every environment.
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "state" {
  bucket = local.bucket_name
  tags   = local.tags
}

# Keep every version of the state → recover from a bad apply or deletion.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

# State can contain secrets, so encrypt it at rest.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# State must never be publicly reachable.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------------------------
# DynamoDB table: the state LOCK.
# Stops two people (or two pipelines) from running `apply` at the same time
# and corrupting the shared state. PAY_PER_REQUEST = pay only per lock op.
# ---------------------------------------------------------------------------
resource "aws_dynamodb_table" "lock" {
  name         = local.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  tags = local.tags
}
