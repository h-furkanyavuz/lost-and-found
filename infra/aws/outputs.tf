output "media_bucket_name" {
  value = aws_s3_bucket.media.bucket
}

output "thumbnail_lambda_name" {
  value = aws_lambda_function.thumbnail.function_name
}

output "cosmos_secret_arn" {
  value = aws_secretsmanager_secret.cosmos.arn
}
