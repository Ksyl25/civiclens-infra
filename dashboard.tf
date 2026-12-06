locals {
  api_metric_namespace = "microsoft.app/containerapps"
  api_dashboard_metrics = [
    { name = "Requests", label = "Requêtes HTTP · total", aggregation = 1 },
    { name = "RestartCount", label = "Redémarrages · maximum", aggregation = 3 },
    { name = "WorkingSetBytes", label = "Mémoire utilisée · moyenne", aggregation = 4 },
  ]
}

resource "azurerm_application_insights_workbook" "production" {
  name                = "5a888079-4ff6-4e8d-a5a2-f71b0f664f91"
  display_name        = "CivicLens - Supervision"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  description         = "Métriques Azure Monitor de l’API CivicLens sur les dernières 24 heures."
  tags                = azurerm_resource_group.production.tags

  data_json = jsonencode({
    version = "Notebook/1.0"
    items = concat(
      [{
        type = 1
        name = "presentation"
        content = {
          json = "# Supervision CivicLens\nAPI de production · France Central · 24 dernières heures"
        }
      }],
      [for metric in local.api_dashboard_metrics : {
        type = 10
        name = metric.name
        content = {
          version      = "MetricsItem/2.0"
          chartId      = format("civiclens-%s", lower(metric.name))
          title        = metric.label
          size         = 1
          chartType    = 2
          resourceType = local.api_metric_namespace
          resourceIds  = [azurerm_container_app.api.id]
          timeContext  = { durationMs = 86400000 }
          metrics = [{
            namespace   = local.api_metric_namespace
            metric      = format("%s--%s", local.api_metric_namespace, metric.name)
            aggregation = metric.aggregation
          }]
        }
      }]
    )
    fallbackResourceIds = [azurerm_container_app.api.id]
  })
}

resource "azurerm_portal_dashboard" "production" {
  name                = "dash-civiclens-prod"
  resource_group_name = azurerm_resource_group.production.name
  location            = azurerm_resource_group.production.location
  tags                = azurerm_resource_group.production.tags

  dashboard_properties = jsonencode({
    lenses = { "0" = {
      order = 0
      parts = { "0" = {
        position = {
          x       = 0
          y       = 0
          colSpan = 10
          rowSpan = 3
        }
        metadata = {
          type   = "Extension/HubsExtension/PartType/MarkdownPart"
          inputs = []
          settings = {
            content = {
              settings = {
                title    = "Supervision CivicLens"
                subtitle = "Azure Monitor · France Central"
                content  = format("[Ouvrir les trois graphiques dans le classeur Azure Monitor](https://portal.azure.com/#resource%s/overview)\n\nRequêtes HTTP, redémarrages et mémoire de l’API sur les dernières 24 heures.", azurerm_application_insights_workbook.production.id)
              }
            }
          }
        }
      } }
    } }
    metadata = {}
  })
}
