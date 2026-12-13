data "azurerm_client_config" "current" {}

locals {
  tags = {
    project    = "lost-and-found"
    managed_by = "terraform"
  }
  # Naming convention shared with infra/aws
  media_bucket_name = "lostfound-media-${var.name_suffix}"
}

resource "azurerm_resource_group" "main" {
  name     = "rg-lostfound-${var.name_suffix}"
  location = var.location
  tags     = local.tags
}
