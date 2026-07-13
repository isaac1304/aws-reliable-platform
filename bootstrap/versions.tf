terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # NOTE: bootstrap uses LOCAL state on purpose.
  # It's the chicken-and-egg step that CREATES the remote backend
  # that every other environment (envs/*) will then use.
}
