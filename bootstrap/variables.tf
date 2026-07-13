variable "project" {
  description = "Short name. Prefixes the created resources (bucket, labels)."
  type        = string
  default     = "reliable-platform"
}

variable "project_id" {
  description = "GCP project ID that will own the state bucket. Must be an existing project you can create resources in."
  type        = string
}

variable "region" {
  description = "GCP region where the state bucket lives."
  type        = string
  default     = "us-central1"
}
