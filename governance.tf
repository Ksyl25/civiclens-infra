resource "azurerm_policy_definition" "required_tags" {
  name         = "civiclens-required-tags"
  display_name = "CivicLens — auditer les tags obligatoires"
  description  = "Vérifie les ressources qui prennent en charge les tags et la localisation."
  policy_type  = "Custom"
  mode         = "Indexed"

  policy_rule = jsonencode({
    if = {
      anyOf = [
        for tag in ["owner", "project", "environment"] : {
          field  = format("tags['%s']", tag)
          exists = "false"
        }
      ]
    }
    then = { effect = "audit" }
  })
}

resource "azurerm_resource_group_policy_assignment" "required_tags" {
  name                 = "civiclens-required-tags"
  display_name         = "CivicLens — auditer les tags obligatoires"
  resource_group_id    = azurerm_resource_group.production.id
  policy_definition_id = azurerm_policy_definition.required_tags.id
}
