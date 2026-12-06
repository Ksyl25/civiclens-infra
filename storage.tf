locals {
  storage_services = toset(["blob", "queue", "table"])
}

resource "azurerm_storage_account" "incidents" {
  name                            = format("civiclensdata%s", substr(replace(var.subscription_id, "-", ""), 0, 10))
  resource_group_name             = azurerm_resource_group.production.name
  location                        = azurerm_resource_group.production.location
  account_kind                    = "StorageV2"
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
  public_network_access_enabled   = false
  tags                            = azurerm_resource_group.production.tags
}

resource "azurerm_storage_container" "photos" {
  name                  = "incident-photos"
  storage_account_id    = azurerm_storage_account.incidents.id
  container_access_type = "private"
}

resource "azurerm_resource_group_template_deployment" "incidents_table" {
  name                = "civiclens-incidents-table"
  resource_group_name = azurerm_resource_group.production.name
  deployment_mode     = "Incremental"
  tags                = azurerm_resource_group.production.tags

  template_content = jsonencode({
    "$schema"      = "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#"
    contentVersion = "1.0.0.0"
    resources = [{
      type       = "Microsoft.Storage/storageAccounts/tableServices/tables"
      apiVersion = "2023-05-01"
      name       = format("%s/default/Incidents", azurerm_storage_account.incidents.name)
      properties = {}
    }]
  })
}

resource "azurerm_storage_queue" "analysis" {
  name               = "incident-analysis"
  storage_account_id = azurerm_storage_account.incidents.id
}

resource "azurerm_storage_management_policy" "photos" {
  storage_account_id = azurerm_storage_account.incidents.id

  rule {
    name    = "expire-incident-photos"
    enabled = true
    filters {
      prefix_match = ["incident-photos/"]
      blob_types   = ["blockBlob"]
    }
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 30
      }
    }
  }
}

resource "azurerm_private_dns_zone" "storage" {
  for_each            = local.storage_services
  name                = "privatelink.${each.key}.core.windows.net"
  resource_group_name = azurerm_resource_group.production.name
  tags                = azurerm_resource_group.production.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "storage" {
  for_each              = local.storage_services
  name                  = "link-civiclens-${each.key}"
  resource_group_name   = azurerm_resource_group.production.name
  private_dns_zone_name = azurerm_private_dns_zone.storage[each.key].name
  virtual_network_id    = azurerm_virtual_network.production.id
  registration_enabled  = false
  tags                  = azurerm_resource_group.production.tags
}

resource "azurerm_private_endpoint" "storage" {
  for_each            = local.storage_services
  name                = "pe-civiclens-${each.key}"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  subnet_id           = azurerm_subnet.data.id
  tags                = azurerm_resource_group.production.tags

  private_service_connection {
    name                           = "psc-civiclens-${each.key}"
    is_manual_connection           = false
    private_connection_resource_id = azurerm_storage_account.incidents.id
    subresource_names              = [each.key]
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.storage[each.key].id]
  }
}
