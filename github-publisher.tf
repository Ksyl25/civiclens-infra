resource "azurerm_user_assigned_identity" "github_publisher" {
  name                = "id-civiclens-github-publisher"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  tags                = azurerm_resource_group.production.tags
}

resource "azurerm_federated_identity_credential" "github_publisher" {
  name                      = "civiclens-app-main"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_publisher.id
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "repo:Ksyl25@158053199/civiclens-app@1485473483:ref:refs/heads/main"
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "github_publisher" {
  scope                = azurerm_container_registry.production.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github_publisher.principal_id
  principal_type       = "ServicePrincipal"
}

output "github_publisher_client_id" {
  value = azurerm_user_assigned_identity.github_publisher.client_id
}
