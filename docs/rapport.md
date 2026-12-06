# CivicLens — Rapport de déploiement

Document de travail. Les éléments qui restent à vérifier seront complétés avec les résultats de production.

## 1. Contexte et objectifs

CivicLens permet à un citoyen de signaler un problème urbain à partir d’une photo et d’une description. Le parcours prévu conserve la suggestion automatique et la catégorie retenue par le citoyen afin que l’équipe puisse analyser les corrections.

## 2. Vue d’ensemble de l’architecture

Le code applicatif et Terraform sont maintenus dans deux dépôts. GitHub Actions publie une image identifiée par le SHA du commit. Terraform sélectionne une image par son digest et configure l’API publique sur Azure Container Apps. Le traitement asynchrone sera ajouté dans le même environnement.

Diagramme draw.io et comparaison détaillée à compléter après intégration du stockage et du worker.

## 3. Conception du stockage

L’état Terraform utilise un conteneur Blob dédié, privé et versionné, avec réplication LRS. Le backend s’authentifie via Microsoft Entra ID et verrouille l’état par bail Blob.

Le compte applicatif standard LRS est distinct du backend Terraform. Les photos vont dans Blob Storage et expirent après 30 jours. Les fiches restent dans Table Storage et les messages de traitement passent par Queue Storage. Un point de terminaison privé et une zone DNS par service permettent un accès depuis le VNet. L’utilisation par l’API et le worker reste à vérifier avec leurs accès RBAC.

## 4. Conception du calcul

Le profil Consumption peut ramener l’API à zéro réplique et monter jusqu’à deux. Une première requête après une période inactive peut subir un démarrage à froid. Il reste à mesurer ce délai et à définir le déclenchement du worker.

## 5. Conception du réseau

Le VNet `10.20.0.0/16` contient `10.20.0.0/24` pour Container Apps et `10.20.1.0/24` pour les futurs points de terminaison privés. L’API accepte le trafic entrant en HTTPS.

| Priorité NSG données | Source | Port de destination | Action |
|---|---|---|---|
| 100 | Sous-réseau applications | 443/TCP | Autoriser |
| 110 | Toutes | Tous | Refuser les autres flux entrants |

Diagramme réseau et test des flux privés à compléter après création des points de terminaison.

## 6. Ingénierie cloud native

Les branches `main` sont protégées et les contrôles CI requis avant fusion. Le workflow Terraform exécute formatage en mode vérification, initialisation sans backend et validation. Le workflow applicatif vérifie les tests et construit l’image.

Le workflow de publication s’authentifie par OIDC, publie depuis `main` et expose le digest en fin d’exécution. Captures et application des douze facteurs à compléter.

## 7. Sécurité, gouvernance et supervision

L’identité de publication dispose de `AcrPush` au niveau du registre. L’identité de l’API dispose de `AcrPull` au même périmètre. Terraform déclare `owner`, `project` et `environment` sur les ressources compatibles. La stratégie Azure marque les ressources concernées sans les trois tags comme non conformes.

Les trois règles Azure Monitor suivent les erreurs HTTP 5xx, les redémarrages et la mémoire de l’API. Un tableau de bord Azure regroupe le trafic, les redémarrages et l’utilisation mémoire. La capture du tableau de bord et le test de déclenchement restent à ajouter. Key Vault et la matrice des accès aux données restent à compléter.

## 8. Analyse des coûts

Chiffrage mensuel à compléter en France Central avec le registre Basic, les requêtes Container Apps, le stockage, l’analyse d’images et la collecte de journaux.

## 9. Limites et enseignements

Les deux premières tentatives de publication depuis l’agent ACR ont rencontré une erreur de résolution DNS pendant l’envoi. La publication depuis GitHub Actions a ensuite été vérifiée dans ACR. Azure a requis un sujet OIDC incluant les identifiants immuables de l’organisation du dépôt et du dépôt.

## 10. Annexes

- [Dépôt application](https://github.com/Ksyl25/civiclens-app)
- [Dépôt infrastructure et procédure de mise en service](https://github.com/Ksyl25/civiclens-infra)
