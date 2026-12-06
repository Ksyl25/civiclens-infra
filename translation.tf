locals {
  translator_name = format("civiclens-traduction-%s", substr(replace(var.subscription_id, "-", ""), 0, 10))
}

resource "azurerm_cognitive_account" "translator" {
  name                  = local.translator_name
  custom_subdomain_name = local.translator_name
  resource_group_name   = azurerm_resource_group.production.name
  location              = azurerm_resource_group.production.location
  kind                  = "TextTranslation"
  sku_name              = "F0"
  local_auth_enabled    = false
  tags                  = azurerm_resource_group.production.tags
}
