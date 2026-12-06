data "azurerm_client_config" "current" {}

variable "tracking_key" {
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
  description = "Valeur fournie uniquement lors de la création ou rotation du secret Key Vault."
}

variable "tracking_key_version" {
  type        = number
  default     = 1
  description = "Incrémenter lors de la rotation volontaire de la clé de suivi."
}

variable "operator_key" {
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
  description = "Code de gestion aléatoire sur 32 octets encodé en Base64."
}

variable "operator_key_version" {
  type        = number
  default     = 1
  description = "Incrémenter pour renouveler le code de gestion."
}

resource "azurerm_key_vault" "production" {
  name                       = format("kv-civiclens-%s", substr(replace(var.subscription_id, "-", ""), 0, 10))
  resource_group_name        = azurerm_resource_group.production.name
  location                   = azurerm_resource_group.production.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  tags                       = azurerm_resource_group.production.tags
}

resource "azurerm_role_assignment" "vault_operator" {
  scope                = azurerm_key_vault.production.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_secret" "tracking" {
  name             = "civiclens-tracking-key"
  key_vault_id     = azurerm_key_vault.production.id
  value_wo         = var.tracking_key
  value_wo_version = var.tracking_key_version
  tags             = azurerm_resource_group.production.tags

  depends_on = [azurerm_role_assignment.vault_operator]
}

resource "azurerm_role_assignment" "api_tracking_key" {
  scope                = format("%s/secrets/%s", azurerm_key_vault.production.id, azurerm_key_vault_secret.tracking.name)
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.api.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_key_vault_secret" "operator" {
  name             = "civiclens-operator-key"
  key_vault_id     = azurerm_key_vault.production.id
  value_wo         = var.operator_key
  value_wo_version = var.operator_key_version
  tags             = azurerm_resource_group.production.tags

  depends_on = [azurerm_role_assignment.vault_operator]
}

resource "azurerm_role_assignment" "api_operator_key" {
  scope                = format("%s/secrets/%s", azurerm_key_vault.production.id, azurerm_key_vault_secret.operator.name)
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.api.principal_id
  principal_type       = "ServicePrincipal"
}

output "key_vault_name" {
  value = azurerm_key_vault.production.name
}

locals {
  photo_scope = format("%s/blobServices/default/containers/%s", azurerm_storage_account.incidents.id, azurerm_storage_container.photos.name)
  table_scope = format("%s/tableServices/default/tables/Incidents", azurerm_storage_account.incidents.id)
  queue_scope = format("%s/queueServices/default/queues/%s", azurerm_storage_account.incidents.id, azurerm_storage_queue.analysis.name)

  api_roles = {
    photos = { scope = local.photo_scope, role = "Storage Blob Data Contributor" }
    table  = { scope = local.table_scope, role = "Storage Table Data Contributor" }
    queue  = { scope = local.queue_scope, role = "Storage Queue Data Message Sender" }
  }
  worker_roles = {
    photos = { scope = local.photo_scope, role = "Storage Blob Data Reader" }
    table  = { scope = local.table_scope, role = "Storage Table Data Contributor" }
    queue  = { scope = local.queue_scope, role = "Storage Queue Data Message Processor" }
    vision = { scope = azurerm_cognitive_account.vision.id, role = "Cognitive Services User" }
    text   = { scope = azurerm_cognitive_account.translator.id, role = "Cognitive Services User" }
    acr    = { scope = azurerm_container_registry.production.id, role = "AcrPull" }
  }
}

resource "azurerm_role_assignment" "api_data" {
  for_each             = local.api_roles
  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.api.principal_id
  principal_type       = "ServicePrincipal"

  depends_on = [azurerm_resource_group_template_deployment.incidents_table]
}

resource "azurerm_role_assignment" "worker" {
  for_each             = local.worker_roles
  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.worker.principal_id
  principal_type       = "ServicePrincipal"

  depends_on = [azurerm_resource_group_template_deployment.incidents_table]
}
