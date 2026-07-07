variable "project" {
  description = "Project name. Prefixes the created resources."
  type        = string
  default     = "aws-reliable-platform"
}

variable "region" {
  description = "AWS region where the state backend lives."
  type        = string
  default     = "us-east-1"
}
