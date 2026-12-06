locals {
  api_alerts = {
    http-5xx = {
      metric      = "Requests"
      aggregation = "Total"
      threshold   = 4
      description = "Au moins cinq réponses HTTP 5xx en cinq minutes."
      dimension   = true
    }
    restarts = {
      metric      = "RestartCount"
      aggregation = "Maximum"
      threshold   = 2
      description = "Plus de deux redémarrages cumulés d’une réplique."
      dimension   = false
    }
    memory = {
      metric      = "WorkingSetBytes"
      aggregation = "Average"
      threshold   = 456340275
      description = "Mémoire moyenne au-dessus de 85 % de la limite 0,5 Gio."
      dimension   = false
    }
  }
}

resource "azurerm_monitor_metric_alert" "api" {
  for_each            = local.api_alerts
  name                = "civiclens-api-${each.key}"
  resource_group_name = azurerm_resource_group.production.name
  scopes              = [azurerm_container_app.api.id]
  description         = each.value.description
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = azurerm_resource_group.production.tags

  criteria {
    metric_namespace = "Microsoft.App/containerapps"
    metric_name      = each.value.metric
    aggregation      = each.value.aggregation
    operator         = "GreaterThan"
    threshold        = each.value.threshold

    dynamic "dimension" {
      for_each = each.value.dimension ? [1] : []
      content {
        name     = "statusCodeCategory"
        operator = "Include"
        values   = ["5xx"]
      }
    }
  }
}
