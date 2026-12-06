# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le rapport de CivicLens. La configuration initiale déclare le groupe de ressources de production. Elle est destinée à utiliser un backend Azure Storage une fois le stockage de l’état initialisé.

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.

## Initialisation Azure

Depuis PowerShell 7, sélectionner l’abonnement dans Azure CLI puis lancer `./bootstrap-state.ps1`. Le script initialise le conteneur d’état privé et versionné, avec accès via Microsoft Entra ID. Le backend Azure verrouille les opérations d’écriture par bail Blob.

Renseigner `$env:TF_VAR_subscription_id = az account show --query id -o tsv`, puis exécuter `terraform plan -var-file=prod.tfvars -out=prod.tfplan`. Après avoir contrôlé le plan, utiliser `terraform apply prod.tfplan`. Vérifier l’API avec `terraform output -raw application_url` et le chemin `/healthz`.

Pour repartir de zéro, créer d’abord le registre et l’identité de publication avec `terraform apply -var-file=prod.tfvars -target=azurerm_federated_identity_credential.github_publisher -target=azurerm_role_assignment.github_publisher`. Cette application ciblée sert uniquement à publier la première image. Suivre ensuite le README du dépôt applicatif, mettre son digest dans `prod.tfvars` et lancer l’application complète du plan.

Utiliser `terraform destroy -var-file=prod.tfvars` avec le même backend pour supprimer les ressources de production. Le stockage d’état est géré séparément.
