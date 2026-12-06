# CivicLens — Rapport de déploiement

Document de travail. Les éléments qui restent à vérifier seront complétés avec les résultats de production.

## 1. Contexte et objectifs

CivicLens permet de signaler un problème urbain à partir d’une photo. La note et la position sont facultatives. Azure Vision produit une description libre et des mots-clés. La note du citoyen est conservée séparément et peut être modifiée après l’envoi. L’équipe suit les interventions dans un espace protégé.

La carte publique est limitée à la Métropole européenne de Lille et affiche les signalements actifs dont la publication a été autorisée. Les points permettent d’ouvrir les fiches et les photos. Le tableau de bord compte séparément les signalements publics et les trois exemples fictifs, avec une répartition par gravité déclarée et par zone. Les photos de démonstration sont [créditées dans le dépôt applicatif](https://github.com/Ksyl25/civiclens-app/blob/main/public/demo/CREDITS.md).

## 2. Vue d’ensemble de l’architecture

Le code applicatif et Terraform sont maintenus dans deux dépôts. GitHub Actions publie une image identifiée par le SHA du commit. Terraform référence son digest. Azure Container Apps exécute deux composants dans le même environnement. L’API publique accepte le signalement et dépose son identifiant dans Queue Storage. Le worker sans ingress lit la file, récupère la photo, interroge Azure AI Vision et enregistre la description et les mots-clés dans Table Storage.

Diagramme draw.io et comparaison détaillée à compléter après intégration du stockage et du worker.

## 3. Conception du stockage

L’état Terraform utilise un conteneur Blob dédié, privé et versionné, avec réplication LRS. Le backend s’authentifie via Microsoft Entra ID et verrouille l’état par bail Blob.

Le compte applicatif standard LRS est distinct du backend Terraform. Les photos vont dans Blob Storage et expirent après 30 jours. Les fiches restent dans Table Storage et les messages de traitement passent par Queue Storage. Un point de terminaison privé et une zone DNS par service permettent un accès depuis le VNet. Le test de production a exercé ces accès avec les identités de l’API et du worker. La réplication locale limite le coût de la démonstration et expose les données à une panne régionale.

## 4. Conception du calcul

Le profil Consumption peut ramener l’API à zéro réplique et monter jusqu’à deux. Une première requête après une période inactive peut subir un démarrage à froid. Le worker utilise une réplique permanente et interroge la file toutes les cinq secondes lorsqu’elle est vide. Ce choix simplifie la démonstration, au prix d’une consommation résiduelle en veille. Une mise à l’échelle événementielle sur la profondeur de la file permettrait d’économiser cette consommation.

## 5. Conception du réseau

Le VNet `10.20.0.0/16` contient `10.20.0.0/24` pour Container Apps et `10.20.1.0/24` pour les points de terminaison privés. L’API accepte le trafic entrant en HTTPS. Vision et Key Vault utilisent leurs points de terminaison de service accessibles depuis Internet, avec authentification Microsoft Entra ID.

| Priorité NSG données | Source | Port de destination | Action |
|---|---|---|---|
| 100 | Sous-réseau applications | 443/TCP | Autoriser |
| 110 | Toutes | Tous | Refuser les autres flux entrants |

Diagramme réseau et test des flux privés à compléter après création des points de terminaison.

## 6. Ingénierie cloud native

Les branches `main` sont protégées et les contrôles CI requis avant fusion. Le workflow Terraform exécute formatage en mode vérification, initialisation sans backend et validation. Le workflow applicatif vérifie les tests et construit l’image.

Le workflow de publication s’authentifie par OIDC, publie depuis `main` et expose le digest en fin d’exécution. Captures et application des douze facteurs à compléter.

## 7. Sécurité, gouvernance et supervision

| Identité | Permissions |
|---|---|
| GitHub Actions | Publication d’images au niveau du registre (`AcrPush`) depuis la branche `main`. |
| API | Lecture d’images ACR, accès aux photos et aux fiches, émission de messages et lecture des deux secrets dédiés à la signature et à la gestion. |
| Worker | Lecture d’images ACR et des photos, consommation des messages, mise à jour des résultats dans Table Storage et appel de Vision via Entra ID. |
| Opérateur Terraform | Gestion des secrets au niveau du coffre pour créer et faire tourner la clé de suivi. |

Terraform transmet la clé de signature et le code de gestion à Key Vault avec des attributs en écriture seule. Le contrôle de l’état distant a confirmé que leurs valeurs en sont absentes. Le code de gestion donne un accès partagé aux membres habilités. Une authentification individuelle permettrait de révoquer un accès sans remplacer le code de toute l’équipe. Terraform déclare `owner`, `project` et `environment` sur les ressources compatibles. La stratégie Azure audite les ressources concernées sans les trois tags.

Les trois règles Azure Monitor suivent les erreurs HTTP 5xx, les redémarrages et la mémoire de l’API. Un tableau de bord Azure regroupe le trafic, les redémarrages et l’utilisation mémoire. La capture du tableau de bord et le test de déclenchement restent à ajouter.

## 8. Analyse des coûts

Chiffrage mensuel à compléter en France Central avec le registre Basic, les requêtes Container Apps, le stockage, l’analyse d’images et la collecte de journaux.

## 9. Limites et enseignements

Les deux premières tentatives de publication depuis l’agent ACR ont rencontré une erreur de résolution DNS pendant l’envoi. La publication depuis GitHub Actions a ensuite été vérifiée dans ACR. Azure a requis un sujet OIDC incluant les identifiants immuables de l’organisation du dépôt et du dépôt.

Le test Edge en largeur mobile a vérifié l’ouverture d’une fiche fictive et le chargement de sa photo. Le dépôt d’une photo réelle créditée, sans note initiale, a déclenché l’analyse. Une description Azure Vision est apparue dans le suivi. L’ajout d’une note après l’analyse, la publication volontaire sur la carte et l’ouverture de la photo par son point ont fonctionné. Après retrait, le point a disparu et l’URL publique de la photo a renvoyé HTTP 404. La prise en charge et la résolution sont apparues dans l’historique citoyen. Un appel de l’API de gestion sans code a renvoyé HTTP 401.

Azure Vision renvoie la description en anglais. Le test vérifie l’intégration du service et la présence de sa réponse. Il ne mesure pas sa précision. La gravité est déclarée par l’utilisateur. Les statistiques publiques portent sur les points actifs affichables, avec une limite de 500 signalements réels. Les positions publiques sont arrondies. Les points trop proches à un niveau de zoom sont regroupés et chaque fiche reste aussi accessible dans la liste. La carte dépend du service de tuiles OpenStreetMap.

## 10. Annexes

- [Dépôt application](https://github.com/Ksyl25/civiclens-app)
- [Dépôt infrastructure et procédure de mise en service](https://github.com/Ksyl25/civiclens-infra)
- [Application publique](https://ca-civiclens-api.mangohill-908d262a.francecentral.azurecontainerapps.io/)
- [Publication de l’image de la carte publique](https://github.com/Ksyl25/civiclens-app/actions/runs/47628095632)
- [Script de vérification du parcours citoyen](../tests/smoke-citizen.ps1)
- [Script de vérification dans le navigateur](../tests/smoke-browser.py)
