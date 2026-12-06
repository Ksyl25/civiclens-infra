locals {
  api_dashboard_metrics = ["Requests", "RestartCount", "WorkingSetBytes"]
}

resource "azurerm_portal_dashboard" "production" {
  name                = "dash-civiclens-prod"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  tags                = azurerm_resource_group.production.tags

  dashboard_properties = jsonencode({
    lenses = { "0" = {
      order = 0
      parts = { for index, metric in local.api_dashboard_metrics : tostring(index) => {
        position = {
          x       = 0
          y       = index * 3
          colSpan = 10
          rowSpan = 3
        }
        metadata = {
          type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
          inputs = [{
            name = "queryInputs"
            value = {
              id        = azurerm_container_app.api.id
              chartType = 0
              timespan  = { duration = "PT1H" }
              metrics = [{
                name       = metric
                resourceId = azurerm_container_app.api.id
                namespace  = "Microsoft.App/containerapps"
              }]
            }
          }]
        }
      } }
    } }
    metadata = {}
  })
}
