# Infrastructure CivicLens

Ce dépôt contient la configuration Terraform et le rapport de CivicLens. La configuration initiale déclare le groupe de ressources de production. Elle est destinée à utiliser un backend Azure Storage une fois le stockage de l’état initialisé.

Pour contrôler la configuration localement, exécuter `terraform fmt -check -recursive`, `terraform init -backend=false`, puis `terraform validate` depuis la racine.

## Initialisation Azure

Depuis PowerShell 7, sélectionner l’abonnement dans Azure CLI puis lancer `./bootstrap-state.ps1`. Le script initialise le conteneur d’état privé et versionné, avec accès via Microsoft Entra ID. Le backend Azure verrouille les opérations d’écriture par bail Blob.

Lancer `./deploy-prod.ps1` pour préparer et appliquer le plan après lecture. Le script fournit deux clés aléatoires à Terraform via des variables éphémères. Les attributs AzureRM en écriture seule enregistrent les valeurs dans Key Vault. Les valeurs sont absentes du plan et de l’état. Les numéros de version pilotent les rotations volontaires. Redémarrer la révision de l’API après une rotation. Une rotation de la clé de suivi invalide les anciens liens.

Utiliser `./deploy-prod.ps1 -PlanOnly` pour contrôler les écarts. Le fournisseur exige les variables éphémères même lors d’un plan sans changement. Les valeurs actives sont conservées tant que `tracking_key_version` et `operator_key_version` restent identiques.

Vérifier l’API avec `terraform output -raw application_url` et le chemin `/healthz`. Tester le parcours métier depuis la page d’accueil ou en exécutant `./tests/smoke-citizen.ps1 -BaseUrl <URL> -PhotoPath <photo-de-test>`. Le test crée un signalement dans l’environnement cible.

L’accès gestion se trouve sur `/gestion`. Depuis le portail Azure, ouvrir le coffre retourné par `terraform output -raw key_vault_name`, puis **Secrets**, **civiclens-operator-key** et la version active. Afficher la valeur uniquement pour la saisir dans CivicLens. La conserver hors des captures et du rapport. Un opérateur autorisé peut aussi exécuter `./tests/smoke-management.ps1 -BaseUrl <URL> -VaultName <coffre> -PhotoPath <photo-de-test>` pour vérifier la transition complète.

Le test navigateur facultatif `tests/smoke-browser.py` utilise Python, Playwright et Microsoft Edge. Lancer depuis un processus où `CIVICLENS_TEST_URL` contient l’URL publique et `CIVICLENS_TEST_OPERATOR_CODE` contient le code lu depuis Key Vault. Le test réutilise une photo de démonstration sous licence libre. Il crée un signalement temporairement public, vérifie le retrait de sa photo de la carte, puis le résout. Il n’imprime aucun code.

Le scénario `tests/seed-demo-browser.py` crée dix fiches fictives avec les mêmes outils. Il exige en plus `CIVICLENS_DEMO_CHECKPOINT`, un chemin temporaire privé hors du dépôt, qui conserve les liens de suivi pendant la vérification pour éviter les doublons en cas de relance. Supprimer ce fichier à la fin du scénario. Les fiches sont identifiées comme démonstration via l’accès opérateur avant leur publication.

Pour repartir de zéro, créer d’abord le registre et l’identité de publication avec `terraform apply -var-file=prod.tfvars -target=azurerm_federated_identity_credential.github_publisher -target=azurerm_role_assignment.github_publisher`. Cette application ciblée sert uniquement à publier la première image. Suivre ensuite le README du dépôt applicatif, mettre son digest dans `prod.tfvars` et lancer l’application complète du plan.

Utiliser `./deploy-prod.ps1 -Destroy` avec le même backend pour préparer et confirmer la suppression des ressources de production. Le stockage d’état est géré séparément.
