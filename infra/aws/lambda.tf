# ---------------------------------------------------------------------------
# Serverless function: thumbnail generator, triggered by S3 uploads.
# It writes the thumbnail back to S3 and updates the report in Azure Cosmos DB.
# ---------------------------------------------------------------------------
data "archive_file" "thumbnail" {
  type        = "zip"
  source_dir  = var.thumbnail_lambda_dir
  output_path = "${path.module}/.build/thumbnail.zip"
  excludes    = ["test", "*.test.mjs", "package-lock.json"]
}

resource "aws_cloudwatch_log_group" "thumbnail" {
  name              = "/aws/lambda/lostfound-thumbnail-${var.name_suffix}"
  retention_in_days = 7
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "thumbnail" {
  name               = "lostfound-thumbnail-${var.name_suffix}"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

data "aws_iam_policy_document" "thumbnail" {
  statement {
    sid       = "ReadUploads"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.media.arn}/uploads/*"]
  }
  statement {
    sid       = "WriteThumbnails"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.media.arn}/thumbnails/*"]
  }
  statement {
    sid       = "ReadCosmosSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.cosmos.arn]
  }
  statement {
    sid       = "Logs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.thumbnail.arn}:*"]
  }
}

resource "aws_iam_role_policy" "thumbnail" {
  name   = "thumbnail"
  role   = aws_iam_role.thumbnail.id
  policy = data.aws_iam_policy_document.thumbnail.json
}

resource "aws_lambda_function" "thumbnail" {
  function_name    = "lostfound-thumbnail-${var.name_suffix}"
  role             = aws_iam_role.thumbnail.arn
  runtime          = "nodejs22.x"
  handler          = "index.handler"
  filename         = data.archive_file.thumbnail.output_path
  source_code_hash = data.archive_file.thumbnail.output_base64sha256
  memory_size      = 1024
  timeout          = 60
  architectures    = ["x86_64"]

  environment {
    variables = {
      COSMOS_SECRET_ARN = aws_secretsmanager_secret.cosmos.arn
      COSMOS_DATABASE   = "lostfound"
      COSMOS_CONTAINER  = "reports"
      THUMBNAIL_PREFIX  = "thumbnails/"
      THUMBNAIL_SIZE    = "400"
    }
  }

  depends_on = [aws_cloudwatch_log_group.thumbnail, aws_iam_role_policy.thumbnail]
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowS3Invoke"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.thumbnail.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.media.arn
  source_account = data.aws_caller_identity.current.account_id
}

data "aws_caller_identity" "current" {}
