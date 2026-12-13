# ---------------------------------------------------------------------------
# Web interface: Azure Static Web Apps (Free plan)
# ---------------------------------------------------------------------------
resource "azurerm_static_web_app" "web" {
  name                = "swa-lostfound-${var.name_suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.swa_location
  sku_tier            = "Free"
  sku_size            = "Free"
  tags                = local.tags
}
