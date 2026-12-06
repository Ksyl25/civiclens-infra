# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le rapport de CivicLens. La configuration initiale déclare le groupe de ressources de production. Elle est destinée à utiliser un backend Azure Storage une fois le stockage de l’état initialisé.

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.

## Initialisation Azure

Depuis PowerShell 7, sélectionner l’abonnement dans Azure CLI puis lancer `./bootstrap-state.ps1`. Le script initialise le conteneur d’état privé et versionné, avec accès via Microsoft Entra ID. Le backend Azure verrouille les opérations d’écriture par bail Blob.

Lancer `./deploy-prod.ps1` pour préparer et appliquer le plan après lecture. Le script fournit une clé aléatoire à Terraform via une variable éphémère. L’attribut AzureRM en écriture seule crée la valeur dans Key Vault. La valeur n’est pas enregistrée dans le plan ni dans l’état. Le numéro de version pilote les rotations volontaires. Après une rotation, les anciens liens deviennent invalides au redémarrage de l’API.

Utiliser `./deploy-prod.ps1 -PlanOnly` pour contrôler les écarts. Le fournisseur exige la variable éphémère même lors d’un plan sans changement. La valeur de la clé active est conservée tant que `tracking_key_version` reste identique.

Vérifier l’API avec `terraform output -raw application_url` et le chemin `/healthz`. Tester le parcours métier depuis la page d’accueil ou en exécutant `./tests/smoke-citizen.ps1 -BaseUrl <URL> -PhotoPath <photo-de-test>`. Le test crée un signalement dans l’environnement cible.

Pour repartir de zéro, créer d’abord le registre et l’identité de publication avec `terraform apply -var-file=prod.tfvars -target=azurerm_federated_identity_credential.github_publisher -target=azurerm_role_assignment.github_publisher`. Cette application ciblée sert uniquement à publier la première image. Suivre ensuite le README du dépôt applicatif, mettre son digest dans `prod.tfvars` et lancer l’application complète du plan.

Utiliser `./deploy-prod.ps1 -Destroy` avec le même backend pour préparer et confirmer la suppression des ressources de production. Le stockage d’état est géré séparément.
