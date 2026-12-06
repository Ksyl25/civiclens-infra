resource "azurerm_user_assigned_identity" "worker" {
  name                = "id-civiclens-worker"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  tags                = azurerm_resource_group.production.tags
}

resource "azurerm_container_app" "worker" {
  name                         = "ca-civiclens-worker"
  resource_group_name          = azurerm_resource_group.production.name
  container_app_environment_id = azurerm_container_app_environment.production.id
  workload_profile_name        = "Consumption"
  revision_mode                = "Single"
  tags                         = azurerm_resource_group.production.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.worker.id]
  }

  registry {
    server   = azurerm_container_registry.production.login_server
    identity = azurerm_user_assigned_identity.worker.id
  }

  template {
    min_replicas = 1
    max_replicas = 1

    container {
      name    = "image-analysis"
      image   = format("%s/civiclens-api@%s", azurerm_container_registry.production.login_server, var.api_image_digest)
      command = ["python", "-m", "worker"]
      cpu     = 0.25
      memory  = "0.5Gi"

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.worker.client_id
      }

      env {
        name  = "STORAGE_ACCOUNT"
        value = azurerm_storage_account.incidents.name
      }

      env {
        name  = "VISION_ENDPOINT"
        value = azurerm_cognitive_account.vision.endpoint
      }

      env {
        name  = "TRANSLATOR_ENDPOINT"
        value = format("https://%s.cognitiveservices.azure.com", azurerm_cognitive_account.translator.custom_subdomain_name)
      }
    }
  }

  depends_on = [azurerm_role_assignment.worker, azurerm_private_endpoint.storage]
}
