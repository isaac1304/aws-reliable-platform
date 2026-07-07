terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # NOTE: bootstrap uses LOCAL state on purpose.
  # It's the chicken-and-egg step that CREATES the remote backend
  # that every other environment (envs/*) will then use.
}
