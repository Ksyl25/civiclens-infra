resource "azurerm_container_registry" "production" {
  name                = format("civiclens%s", substr(replace(var.subscription_id, "-", ""), 0, 12))
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = azurerm_resource_group.production.tags
}

output "registry_name" {
  value = azurerm_container_registry.production.name
}
