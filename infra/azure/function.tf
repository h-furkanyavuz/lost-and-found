# ---------------------------------------------------------------------------
# Backend API: Azure Functions on the Flex Consumption plan (scales to zero)
# ---------------------------------------------------------------------------
resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-lostfound-${var.name_suffix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = local.tags
}

resource "azurerm_application_insights" "main" {
  name                 = "appi-lostfound-${var.name_suffix}"
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  workspace_id         = azurerm_log_analytics_workspace.main.id
  application_type     = "Node.JS"
  daily_data_cap_in_gb = 0.1
  tags                 = local.tags
}

resource "azurerm_storage_account" "func" {
  name                            = "stlfapi${var.name_suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

resource "azurerm_storage_container" "deploy" {
  name                  = "app-package"
  storage_account_id    = azurerm_storage_account.func.id
  container_access_type = "private"
}

resource "azurerm_service_plan" "func" {
  name                = "asp-lostfound-${var.name_suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  os_type             = "Linux"
  sku_name            = "FC1"
  tags                = local.tags
}

resource "azurerm_function_app_flex_consumption" "api" {
  name                = "func-lostfound-${var.name_suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  service_plan_id     = azurerm_service_plan.func.id

  storage_container_type      = "blobContainer"
  storage_container_endpoint  = "${azurerm_storage_account.func.primary_blob_endpoint}${azurerm_storage_container.deploy.name}"
  storage_authentication_type = "SystemAssignedIdentity"

  runtime_name           = "node"
  runtime_version        = "22"
  maximum_instance_count = 40
  instance_memory_in_mb  = 2048
  https_only             = true

  identity {
    type = "SystemAssigned"
  }

  site_config {
    # Key Vault reference. Set here and not in app_settings, because the provider reads
    # the setting back into this attribute (app_settings would show drift on every plan).
    application_insights_connection_string = "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.main.name};SecretName=appinsights-connection-string)"

    cors {
      allowed_origins     = concat(["https://${azurerm_static_web_app.web.default_host_name}"], var.extra_cors_origins)
      support_credentials = false
    }
  }

  app_settings = {
    # Identity-based host storage: no connection string anywhere.
    # The azurerm provider always writes an AzureWebJobsStorage connection string with an
    # empty AccountKey, and the Functions host prefers it over __accountName. The explicit
    # empty value overrides it. (The provider does not read this key back, so plans keep
    # showing it as a harmless in-place change.)
    AzureWebJobsStorage              = ""
    AzureWebJobsStorage__accountName = azurerm_storage_account.func.name

    # Secrets: Key Vault references, resolved by the platform with the managed identity
    COSMOS_KEY           = "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.main.name};SecretName=cosmos-key)"
    S3_ACCESS_KEY_ID     = "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.main.name};SecretName=s3-access-key-id)"
    S3_SECRET_ACCESS_KEY = "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.main.name};SecretName=s3-secret-access-key)"

    # Plain, non-secret configuration
    COSMOS_ENDPOINT  = azurerm_cosmosdb_account.main.endpoint
    COSMOS_DATABASE  = azurerm_cosmosdb_sql_database.main.name
    COSMOS_CONTAINER = azurerm_cosmosdb_sql_container.reports.name
    S3_BUCKET        = local.media_bucket_name
    S3_REGION        = var.aws_region
    ENTRA_CLIENT_ID  = var.entra_client_id
    ENTRA_TENANT_ID  = var.entra_tenant_id
  }

  tags = local.tags
}

# Managed identity -> its own storage account (deployment package + host storage)
resource "azurerm_role_assignment" "func_storage" {
  scope                = azurerm_storage_account.func.id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = azurerm_function_app_flex_consumption.api.identity[0].principal_id
}
