# ---------------------------------------------------------------------------
# Cross-cloud link Azure -> AWS: the Azure Functions API creates presigned S3
# URLs. It uses a dedicated IAM user that can only touch this bucket. The
# access key goes straight into Azure Key Vault (never into app settings or git).
# ---------------------------------------------------------------------------
resource "aws_iam_user" "azure_api" {
  name = "lostfound-azure-api-${var.name_suffix}"
}

data "aws_iam_policy_document" "azure_api" {
  statement {
    sid     = "PresignUploadsAndReadMedia"
    actions = ["s3:PutObject", "s3:GetObject"]
    resources = [
      "${aws_s3_bucket.media.arn}/uploads/*",
      "${aws_s3_bucket.media.arn}/thumbnails/*",
    ]
  }
}

resource "aws_iam_user_policy" "azure_api" {
  name   = "media-bucket"
  user   = aws_iam_user.azure_api.name
  policy = data.aws_iam_policy_document.azure_api.json
}

resource "aws_iam_access_key" "azure_api" {
  user = aws_iam_user.azure_api.name
}

resource "azurerm_key_vault_secret" "s3_access_key_id" {
  name         = "s3-access-key-id"
  value        = aws_iam_access_key.azure_api.id
  key_vault_id = data.azurerm_key_vault.main.id
  content_type = "AWS access key id (S3 presign)"
}

resource "azurerm_key_vault_secret" "s3_secret_access_key" {
  name         = "s3-secret-access-key"
  value        = aws_iam_access_key.azure_api.secret
  key_vault_id = data.azurerm_key_vault.main.id
  content_type = "AWS secret access key (S3 presign)"
}
