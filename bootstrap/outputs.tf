# These outputs are what you paste into every environment's backend block.
# After `terraform apply`, run `terraform output` to see them again.

output "state_bucket" {
  description = "S3 bucket name → use as backend 'bucket' in envs/*."
  value       = aws_s3_bucket.state.id
}

output "lock_table" {
  description = "DynamoDB table name → use as backend 'dynamodb_table' in envs/*."
  value       = aws_dynamodb_table.lock.name
}

output "region" {
  description = "Region → use as backend 'region' in envs/*."
  value       = var.region
}
