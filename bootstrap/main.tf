provider "google" {
  project = var.project_id
  region  = var.region
}

locals {
  # GCS bucket names must be globally unique. The GCP project ID is already
  # globally unique, so suffixing with it guarantees a unique bucket name.
  bucket_name = "${var.project}-tfstate-${var.project_id}"

  labels = {
    project    = var.project
    managed_by = "terraform"
    component  = "bootstrap"
  }
}

# ---------------------------------------------------------------------------
# GCS bucket: stores the Terraform state files for every environment.
#
# Unlike AWS (S3 for storage + a DynamoDB table for locking), the GCS backend
# locks state NATIVELY — no separate lock table is needed. That's the main
# simplification of the GCP setup vs the original AWS design.
# ---------------------------------------------------------------------------
resource "google_storage_bucket" "state" {
  name     = local.bucket_name
  location = var.region
  labels   = local.labels

  # Keep every version of the state → recover from a bad apply or deletion.
  versioning {
    enabled = true
  }

  # State can contain secrets → make it impossible to expose publicly and
  # force IAM-only access (no per-object ACLs).
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true

  # Refuse to let `terraform destroy` wipe the state bucket by accident.
  force_destroy = false

  # Bound the cost of versioning: drop state versions once there are many
  # newer ones. State files are tiny, but this keeps the bucket tidy.
  lifecycle_rule {
    condition {
      num_newer_versions = 20
    }
    action {
      type = "Delete"
    }
  }
}
