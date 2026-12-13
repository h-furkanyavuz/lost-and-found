# ---------------------------------------------------------------------------
# Secrets: AWS Secrets Manager holds the Cosmos DB connection data that the
# Lambda needs to update reports in Azure. The value is read from Azure at
# apply time - it never appears in code or in the repository.
# ---------------------------------------------------------------------------
resource "aws_secretsmanager_secret" "cosmos" {
  name                    = "lostfound/cosmos-${var.name_suffix}"
  description             = "Azure Cosmos DB endpoint and key used by the thumbnail Lambda"
  recovery_window_in_days = 0 # allow immediate re-creation after terraform destroy
}

resource "aws_secretsmanager_secret_version" "cosmos" {
  secret_id = aws_secretsmanager_secret.cosmos.id
  secret_string = jsonencode({
    endpoint = data.azurerm_cosmosdb_account.main.endpoint
    key      = data.azurerm_cosmosdb_account.main.primary_key
  })
}
