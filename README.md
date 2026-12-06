# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le rapport de CivicLens. La configuration initiale déclare le groupe de ressources de production. Elle est destinée à utiliser un backend Azure Storage une fois le stockage de l’état initialisé.

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.

## Initialisation Azure

Depuis PowerShell 7, sélectionner l’abonnement dans Azure CLI puis lancer `./bootstrap-state.ps1`. Le script initialise le conteneur d’état privé et versionné, avec accès via Microsoft Entra ID. Le backend Azure verrouille les opérations d’écriture par bail Blob.

Renseigner `$env:TF_VAR_subscription_id = az account show --query id -o tsv`, puis exécuter `terraform plan -out=prod.tfplan`. Après avoir contrôlé le plan, utiliser `terraform apply prod.tfplan` pour créer le groupe et le registre Basic. Utiliser `terraform destroy` avec le même backend pour supprimer les ressources de production. Le stockage d’état est géré séparément.
