locals {
  api_dashboard_metrics = [
    { name = "Requests", label = "Requêtes HTTP", aggregation = 1 },
    { name = "RestartCount", label = "Redémarrages", aggregation = 3 },
    { name = "WorkingSetBytes", label = "Mémoire utilisée", aggregation = 4 },
  ]

  api_metric_resource = {
    id                 = azurerm_container_app.api.id
    resourceType       = "Microsoft.App/containerApps"
    isMdmMetricEnabled = true
  }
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
              id               = azurerm_container_app.api.id
              resourceMetadata = local.api_metric_resource
              chartType        = 0
              timespan         = { duration = "PT24H" }
              metrics = [{
                name             = metric.name
                resourceId       = azurerm_container_app.api.id
                resourceMetadata = local.api_metric_resource
                namespace        = "Microsoft.App/containerapps"
                aggregationType  = metric.aggregation
              }]
            }
          }]
          settings = { content = { title = metric.label } }
        }
      } }
    } }
    metadata = {}
  })
}
