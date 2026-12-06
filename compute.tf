variable "api_image_digest" {
  type        = string
  description = "Digest de l’image CivicLens publiée dans ACR."

  validation {
    condition     = can(regex("^sha256:[0-9a-f]{64}$", var.api_image_digest))
    error_message = "Le digest doit être au format sha256 suivi de 64 caractères hexadécimaux."
  }
}

resource "azurerm_container_app_environment" "production" {
  name                               = "cae-civiclens-prod"
  resource_group_name                = azurerm_resource_group.production.name
  location                           = azurerm_resource_group.production.location
  infrastructure_subnet_id           = azurerm_subnet.applications.id
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.production.id
  infrastructure_resource_group_name = "rg-civiclens-containerapps-managed"
  tags                               = azurerm_resource_group.production.tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_user_assigned_identity" "api" {
  name                = "id-civiclens-api"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  tags                = azurerm_resource_group.production.tags
}

resource "azurerm_role_assignment" "api_pull" {
  scope                = azurerm_container_registry.production.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.api.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_container_app" "api" {
  name                         = "ca-civiclens-api"
  resource_group_name          = azurerm_resource_group.production.name
  container_app_environment_id = azurerm_container_app_environment.production.id
  workload_profile_name        = "Consumption"
  revision_mode                = "Single"
  tags                         = azurerm_resource_group.production.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.api.id]
  }

  registry {
    server   = azurerm_container_registry.production.login_server
    identity = azurerm_user_assigned_identity.api.id
  }

  ingress {
    external_enabled = true
    target_port      = 8000
    transport        = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0
    max_replicas = 2
    container {
      name   = "api"
      image  = format("%s/civiclens-api@%s", azurerm_container_registry.production.login_server, var.api_image_digest)
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.api.client_id
      }
      env {
        name  = "STORAGE_ACCOUNT"
        value = azurerm_storage_account.incidents.name
      }
      env {
        name  = "KEY_VAULT_URL"
        value = azurerm_key_vault.production.vault_uri
      }
      readiness_probe {
        transport = "HTTP"
        port      = 8000
        path      = "/healthz"
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.api_pull,
    azurerm_role_assignment.api_data,
    azurerm_role_assignment.api_tracking_key,
    azurerm_role_assignment.api_operator_key,
    azurerm_private_endpoint.storage,
  ]
}

output "application_url" {
  value = format("https://%s", azurerm_container_app.api.ingress[0].fqdn)
}
