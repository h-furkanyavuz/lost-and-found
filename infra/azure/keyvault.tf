# ---------------------------------------------------------------------------
# Secrets: Azure Key Vault (RBAC mode). The Function App reads secrets through
# Key Vault references, so no secret value is ever stored in app settings.
# ---------------------------------------------------------------------------
resource "azurerm_key_vault" "main" {
  name                       = "kv-lostfound-${var.name_suffix}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
  tags                       = local.tags
}

# The identity running Terraform (GitHub Actions via OIDC) may manage secrets.
resource "azurerm_role_assignment" "kv_deployer" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# The Function App's managed identity may only read secrets.
resource "azurerm_role_assignment" "kv_function" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_function_app_flex_consumption.api.identity[0].principal_id
}

# RBAC changes take a moment to propagate.
resource "time_sleep" "kv_rbac" {
  depends_on      = [azurerm_role_assignment.kv_deployer]
  create_duration = "90s"
}

resource "azurerm_key_vault_secret" "cosmos_key" {
  name         = "cosmos-key"
  value        = azurerm_cosmosdb_account.main.primary_key
  key_vault_id = azurerm_key_vault.main.id
  content_type = "Cosmos DB primary key"
  depends_on   = [time_sleep.kv_rbac]
}

resource "azurerm_key_vault_secret" "appinsights" {
  name         = "appinsights-connection-string"
  value        = azurerm_application_insights.main.connection_string
  key_vault_id = azurerm_key_vault.main.id
  content_type = "Application Insights connection string"
  depends_on   = [time_sleep.kv_rbac]
}

# NOTE: the secrets "s3-access-key-id" and "s3-secret-access-key" are written by
# infra/aws (that stack creates the AWS IAM user) - see infra/aws/azure_link.tf.
