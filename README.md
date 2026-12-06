# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le rapport de CivicLens. La configuration initiale déclare le groupe de ressources de production. Elle est destinée à utiliser un backend Azure Storage une fois le stockage de l’état initialisé.

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.
