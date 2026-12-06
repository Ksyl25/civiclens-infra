resource "azurerm_log_analytics_workspace" "production" {
  name                = "log-civiclens-prod"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = azurerm_resource_group.production.tags
}
