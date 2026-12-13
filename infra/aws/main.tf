locals {
  # Naming convention shared with infra/azure
  bucket_name         = "lostfound-media-${var.name_suffix}"
  azure_rg            = "rg-lostfound-${var.name_suffix}"
  azure_cosmos        = "cosmos-lostfound-${var.name_suffix}"
  azure_key_vault     = "kv-lostfound-${var.name_suffix}"
  azure_static_webapp = "swa-lostfound-${var.name_suffix}"
}

# ---------------------------------------------------------------------------
# Information read from the Azure stack (the Azure stack is applied first)
# ---------------------------------------------------------------------------
data "azurerm_cosmosdb_account" "main" {
  name                = local.azure_cosmos
  resource_group_name = local.azure_rg
}

data "azurerm_static_web_app" "web" {
  name                = local.azure_static_webapp
  resource_group_name = local.azure_rg
}

data "azurerm_key_vault" "main" {
  name                = local.azure_key_vault
  resource_group_name = local.azure_rg
}
