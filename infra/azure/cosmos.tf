# ---------------------------------------------------------------------------
# Database: Cosmos DB for NoSQL (free tier: 1000 RU/s + 25 GB free)
# ---------------------------------------------------------------------------
resource "azurerm_cosmosdb_account" "main" {
  name                = "cosmos-lostfound-${var.name_suffix}"
  location            = var.cosmos_location
  resource_group_name = azurerm_resource_group.main.name
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"
  free_tier_enabled   = var.cosmos_free_tier

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = var.cosmos_location
    failover_priority = 0
  }

  dynamic "capabilities" {
    for_each = var.cosmos_free_tier ? [] : [1]
    content {
      name = "EnableServerless"
    }
  }

  tags = local.tags
}

resource "azurerm_cosmosdb_sql_database" "main" {
  name                = "lostfound"
  resource_group_name = azurerm_resource_group.main.name
  account_name        = azurerm_cosmosdb_account.main.name
  # Shared throughput inside the free 1000 RU/s (not allowed in serverless mode)
  throughput = var.cosmos_free_tier ? 400 : null
}

resource "azurerm_cosmosdb_sql_container" "reports" {
  name                = "reports"
  resource_group_name = azurerm_resource_group.main.name
  account_name        = azurerm_cosmosdb_account.main.name
  database_name       = azurerm_cosmosdb_sql_database.main.name
  partition_key_paths = ["/id"]

  indexing_policy {
    indexing_mode = "consistent"
    included_path {
      path = "/*"
    }
  }
}
