locals {
  vision_name = format("civiclens-vision-%s", substr(replace(var.subscription_id, "-", ""), 0, 10))
}

resource "azurerm_cognitive_account" "vision" {
  name                  = local.vision_name
  custom_subdomain_name = local.vision_name
  resource_group_name   = azurerm_resource_group.production.name
  location              = azurerm_resource_group.production.location
  kind                  = "ComputerVision"
  sku_name              = "F0"
  local_auth_enabled    = false
  tags                  = azurerm_resource_group.production.tags
}
