# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le [rapport de CivicLens](docs/rapport.md).

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.

## Redéployer depuis zéro

### 1. Préparer l’abonnement Azure

Utiliser PowerShell 7, Azure CLI et Terraform 1.11 ou ultérieur dans la série 1.x. Exécuter les commandes depuis la racine du dépôt infrastructure. Prévoir un abonnement Azure for Students permettant les ressources en France Central, un compte Entra autorisé à créer les ressources, enregistrer les fournisseurs, créer la définition de stratégie et attribuer des rôles RBAC, ainsi que l’accès aux paramètres Actions du dépôt applicatif. Le rôle Propriétaire de l’abonnement couvre les opérations Azure. [Prérequis des attributs Terraform en écriture seule](https://developer.hashicorp.com/terraform/language/manage-sensitive-data/write-only)

```powershell
az login
az account list --output table
$subscriptionId = Read-Host "Identifiant de l’abonnement cible"
az account set --subscription $subscriptionId
if ($LASTEXITCODE -ne 0) { throw "Impossible de sélectionner l’abonnement cible." }
$env:TF_VAR_subscription_id = az account show --query id --output tsv
az account show --output table
```

Vérifier l’abonnement affiché avant de continuer. Enregistrer les fournisseurs utilisés, car leur enregistrement automatique est désactivé dans la configuration AzureRM. [Documentation Azure CLI](https://learn.microsoft.com/cli/azure/provider#az-provider-register)

```powershell
$providers = @(
    'Microsoft.App', 'Microsoft.CognitiveServices', 'Microsoft.ContainerRegistry',
    'Microsoft.Insights', 'Microsoft.KeyVault', 'Microsoft.ManagedIdentity',
    'Microsoft.Network', 'Microsoft.OperationalInsights', 'Microsoft.Portal', 'Microsoft.Storage'
)
foreach ($provider in $providers) {
    $registration = az provider show --namespace $provider --query registrationState --output tsv
    if ($LASTEXITCODE -ne 0) { throw "Impossible de vérifier $provider." }
    if ($registration -ne 'Registered') {
        az provider register --namespace $provider --wait --output none
        if ($LASTEXITCODE -ne 0) { throw "Impossible d’enregistrer $provider." }
    }
}
```

### 2. Initialiser l’état distant et créer le registre

```powershell
./bootstrap-state.ps1
```

Le script initialise le conteneur d’état privé et versionné avec Microsoft Entra ID. Le backend verrouille les écritures par bail Blob. Si la première initialisation renvoie un refus d’accès après l’attribution de `Storage Blob Data Contributor`, attendre la propagation du rôle et relancer `./bootstrap-state.ps1` avant de continuer.

Une fois l’initialisation réussie, créer le registre et l’identité de publication.

```powershell
terraform apply '-input=false' '-var-file=prod.tfvars' `
    '-target=azurerm_federated_identity_credential.github_publisher' `
    '-target=azurerm_role_assignment.github_publisher'
```

Lire le plan et confirmer sa création. Cette application ciblée crée le registre et l’identité de publication avec leurs dépendances. Elle sert à publier la première image avant de créer les composants Container Apps.

### 3. Publier l’image dans le registre cible

Lire les quatre valeurs des variables GitHub Actions dans l’abonnement sélectionné.

```powershell
[ordered]@{
    ACR_NAME = az acr list --resource-group rg-civiclens-prod --query '[0].name' --output tsv
    AZURE_CLIENT_ID = az identity show --resource-group rg-civiclens-prod `
        --name id-civiclens-github-publisher --query clientId --output tsv
    AZURE_TENANT_ID = az account show --query tenantId --output tsv
    AZURE_SUBSCRIPTION_ID = $env:TF_VAR_subscription_id
}
```

Sur [le dépôt applicatif](https://github.com/Ksyl25/civiclens-app), ouvrir **Settings → Secrets and variables → Actions → Variables** et renseigner les quatre variables pour le registre cible. Pour une répétition indépendante d’un déploiement existant, utiliser un dépôt applicatif dédié et adapter avant l’étape 2 le `subject` OIDC dans `github-publisher.tf` au dépôt et à sa branche `main`. Vérifier le format du sujet si le dépôt utilise les identifiants immuables. [Référence GitHub OIDC](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims)

Dans **Actions → Publish image**, lancer **Run workflow** avec la branche `main`. Copier le digest `sha256:…` du résumé de l’exécution réussie et remplacer la valeur de `api_image_digest` dans `prod.tfvars`. Le registre fait partie du nouvel abonnement et doit contenir l’image référencée par ce digest.

### 4. Déployer l’application et la vérifier

```powershell
./deploy-prod.ps1
$appUrl = terraform output -raw application_url
Invoke-RestMethod "$($appUrl.TrimEnd('/'))/healthz"
```

Le script prépare le plan. Après lecture, saisir `APPLIQUER` pour déployer. Le point `/healthz` doit répondre avec `status` égal à `ok`. Au premier appel l’API peut démarrer à froid. Ouvrir ensuite l’URL affichée par `terraform output -raw application_url` et vérifier qu’un signalement avec photo est enregistré et analysé.

## Exploitation

`./deploy-prod.ps1` fournit deux clés aléatoires à Terraform via des variables éphémères. Les attributs AzureRM en écriture seule enregistrent les valeurs dans Key Vault. Les valeurs sont absentes du plan et de l’état. Les numéros de version pilotent les rotations volontaires. Redémarrer la révision de l’API après une rotation. Une rotation de la clé de suivi invalide les anciens liens.

Utiliser `./deploy-prod.ps1 -PlanOnly` pour contrôler les écarts. Le fournisseur exige les variables éphémères même lors d’un plan sans changement. Les valeurs actives sont conservées tant que `tracking_key_version` et `operator_key_version` restent identiques.

Vérifier l’API avec `terraform output -raw application_url` et le chemin `/healthz`. Tester le parcours métier depuis la page d’accueil ou en exécutant `./tests/smoke-citizen.ps1 -BaseUrl <URL> -PhotoPath <photo-de-test>`. Le test crée un signalement dans l’environnement cible.

L’accès gestion se trouve sur `/gestion`. Depuis le portail Azure, ouvrir le coffre retourné par `terraform output -raw key_vault_name`, puis **Secrets**, **civiclens-operator-key** et la version active. Afficher la valeur uniquement pour la saisir dans CivicLens. La conserver hors des captures et du rapport. Un opérateur autorisé peut aussi exécuter `./tests/smoke-management.ps1 -BaseUrl <URL> -VaultName <coffre> -PhotoPath <photo-de-test>` pour vérifier la transition complète.

Le test navigateur facultatif `tests/smoke-browser.py` utilise Python, Playwright et Microsoft Edge. Lancer depuis un processus où `CIVICLENS_TEST_URL` contient l’URL publique et `CIVICLENS_TEST_OPERATOR_CODE` contient le code lu depuis Key Vault. Le test réutilise une photo de démonstration sous licence libre. Il crée un signalement temporairement public, vérifie le retrait de sa photo de la carte, puis le résout. Il n’imprime aucun code.

Le scénario `tests/seed-demo-browser.py` crée dix fiches fictives avec les mêmes outils. Il exige en plus `CIVICLENS_DEMO_CHECKPOINT`, un chemin temporaire privé hors du dépôt, qui conserve les liens de suivi pendant la vérification pour éviter les doublons en cas de relance. Supprimer ce fichier à la fin du scénario. Les fiches sont identifiées comme démonstration via l’accès opérateur avant leur publication.

Utiliser `./deploy-prod.ps1 -Destroy` avec le même backend pour préparer et confirmer la suppression des ressources de production. Le stockage d’état est géré séparément.
