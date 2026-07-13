# These outputs are what you paste into every environment's backend block.
# After `terraform apply`, run `terraform output` to see them again.

output "state_bucket" {
  description = "GCS bucket name → use as backend 'bucket' in envs/*."
  value       = google_storage_bucket.state.name
}

output "project_id" {
  description = "GCP project ID that owns the state bucket."
  value       = var.project_id
}

output "region" {
  description = "Region → used for the bucket and as the default for envs/*."
  value       = var.region
}
