terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  backend "azurerm" {}
}

provider "azurerm" {
  features {
    storage {
      data_plane_available = false
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}

resource "azurerm_resource_group" "production" {
  name     = "rg-civiclens-prod"
  location = "francecentral"
  tags = {
    owner       = "Ksyl25"
    project     = "civiclens"
    environment = "prod"
  }
}

variable "subscription_id" {
  type        = string
  description = "Identifiant de l’abonnement Azure cible."
}

output "resource_group_name" {
  value = azurerm_resource_group.production.name
}
