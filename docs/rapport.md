# CivicLens — Rapport de déploiement

Version du 6 décembre 2026 · Azure for Students · France Central

## 1. Contexte et objectifs

CivicLens permet de signaler un problème urbain à partir d’une photo. La note et la position sont facultatives. Azure Vision produit une description libre et des mots-clés. La note du citoyen est conservée séparément et peut être modifiée après l’envoi. L’équipe suit les interventions dans un espace protégé.

La carte publique affiche les signalements actifs dont la publication a été autorisée dans les 95 communes de la Métropole européenne de Lille. Les filtres combinent commune, gravité, statut et mots recherchés. Les fiches donnent accès à la photo et au suivi. Le tableau de bord distingue les signalements publics des exemples fictifs et présente les tendances sur 7 ou 30 jours. Les photos de démonstration sont [créditées dans le dépôt applicatif](https://github.com/Ksyl25/civiclens-app/blob/main/public/demo/CREDITS.md).

## 2. Vue d’ensemble de l’architecture

Le code applicatif et Terraform sont maintenus dans deux dépôts. GitHub Actions publie une image identifiée par le SHA du commit. Terraform référence son digest. Azure Container Apps exécute deux composants dans le même environnement. L’API publique accepte le signalement et dépose son identifiant dans Queue Storage. Le worker sans ingress lit la file, récupère la photo, interroge Azure AI Vision et enregistre la description et les mots-clés dans Table Storage.

![Architecture de production CivicLens](figures/architecture.png)

[Source draw.io de l’architecture](figures/architecture.drawio)

Une analyse synchrone aurait supprimé la file et le worker, avec des requêtes plus longues et un parcours dépendant de Vision. La file permet d’enregistrer le signalement avant l’analyse, de relancer les traitements transitoirement en échec et de faire évoluer indépendamment les deux composants.

## 3. Conception du stockage

L’état Terraform utilise un conteneur Blob dédié, privé et versionné, avec réplication LRS. Le backend s’authentifie via Microsoft Entra ID et verrouille l’état par bail Blob.

Le compte applicatif standard LRS est distinct du backend Terraform. Les photos vont dans Blob Storage et expirent après 30 jours. Les fiches restent dans Table Storage et les messages de traitement passent par Queue Storage. Un point de terminaison privé et une zone DNS par service permettent un accès depuis le VNet. Le test de production a exercé ces accès avec les identités de l’API et du worker. La réplication locale limite le coût de la démonstration et expose les données à une panne régionale.

## 4. Conception du calcul

Le profil Consumption peut ramener l’API à zéro réplique et monter jusqu’à deux. Une première requête après une période inactive peut subir un démarrage à froid. Le worker utilise une réplique permanente et interroge la file toutes les cinq secondes lorsqu’elle est vide. Un job Azure Container Apps déclenché par la file ferait disparaître le coût permanent, au prix d’une configuration supplémentaire du déclencheur et d’un démarrage à froid pour un premier message. Deux machines virtuelles offriraient davantage de contrôle sur l’environnement, avec maintenance des systèmes, déploiements et supervision supplémentaire. Container Apps a été retenu pour réutiliser la même image Docker et isoler les responsabilités par commande de démarrage et identité.

## 5. Conception du réseau

Le VNet `10.20.0.0/16` contient `10.20.0.0/24` pour Container Apps et `10.20.1.0/24` pour les points de terminaison privés. L’API accepte le trafic entrant en HTTPS. Vision, Translator et Key Vault sont joints par HTTPS avec authentification Microsoft Entra ID. Le worker ne possède aucun ingress.

| Priorité NSG données | Source | Port de destination | Action |
|---|---|---|---|
| 100 | Sous-réseau applications | 443/TCP | Autoriser |
| 110 | Toutes | Tous | Refuser les autres flux entrants |

![Réseau et flux de CivicLens](figures/reseau.png)

[Source draw.io du réseau](figures/reseau.drawio)

Les trois connexions privées Blob, Queue et Table ont été vérifiées à l’état `Approved`. Le compte applicatif refuse le réseau public et les clés partagées. Les tests de production ont exercé les lectures et écritures depuis l’environnement Container Apps.

## 6. Ingénierie cloud native

Les branches `main` sont protégées et les contrôles CI requis avant fusion. Le workflow Terraform exécute formatage en mode vérification, initialisation sans backend et validation. Le workflow applicatif vérifie les tests et construit l’image.

Le workflow de publication s’authentifie par OIDC, publie depuis `main` et expose le digest en fin d’exécution. Terraform utilise ce digest pour déployer la production. L’application du plan reste une étape opérateur documentée.

![CI applicative réussie](figures/ci-application.png)

![CI Terraform réussie](figures/ci-terraform.png)

| Facteur | Application dans CivicLens |
|---|---|
| Base de code | Un dépôt applicatif et un dépôt consacré à l’infrastructure. |
| Dépendances | Versions directes des paquets Python fixées et installation dans Docker. |
| Configuration | Points de terminaison et identifiants séparés du code. Secrets dans Key Vault. |
| Services externes | Blob, Table, Queue, Vision et Translator sont accédés par leurs interfaces. |
| Construction, livraison et exécution | Construction CI, publication du digest puis déploiement Terraform. |
| Processus | API et worker sans stockage local durable. Les fiches restent dans Azure Storage. |
| Port | FastAPI écoute sur le port 8000, derrière l’ingress HTTPS. |
| Concurrence | L’API peut monter à deux répliques. Le worker a une seule réplique, avec reprise par la file. |
| Robustesse du démarrage et de l’arrêt | Contrôle HTTP de disponibilité et reprise après expiration de la visibilité des messages. |
| Parité des environnements | Les tests de CI construisent l’image Docker publiée. Aucun second environnement Azure complet n’est maintenu. |
| Journaux | Événements émis vers la sortie standard et collectés dans Log Analytics. |
| Tâches d’administration | Scripts PowerShell de mise en service et de vérification exécutés à la demande. |

## 7. Sécurité, gouvernance et supervision

| Identité | Permissions |
|---|---|
| GitHub Actions | Publication d’images au niveau du registre (`AcrPush`) depuis la branche `main`. |
| API | Lecture d’images ACR, accès aux photos et aux fiches, émission de messages et lecture des deux secrets dédiés à la signature et à la gestion. |
| Worker | Lecture d’images ACR et des photos, consommation des messages, écriture des résultats dans Table Storage et appel de Vision et Translator via Entra ID. |
| Opérateur Terraform | Gestion des secrets au niveau du coffre pour créer et faire tourner la clé de suivi. |

Terraform transmet la clé de signature et le code de gestion à Key Vault avec des attributs en écriture seule. Le contrôle de l’état distant a confirmé que leurs valeurs en sont absentes. Le code de gestion donne un accès partagé aux membres habilités. Une authentification individuelle permettrait de révoquer un accès sans remplacer le code de toute l’équipe. Terraform déclare `owner`, `project` et `environment` sur les ressources compatibles. La stratégie Azure audite les ressources concernées sans les trois tags.

Les trois règles Azure Monitor sont activées. Elles surveillent au moins cinq réponses HTTP 5xx en cinq minutes, plus de deux redémarrages et une mémoire moyenne supérieure à 85 % de la limite. Le tableau de bord `dash-civiclens-prod` ouvre le classeur **CivicLens - Supervision**. Aucun déclenchement volontaire n’a été réalisé sur la production.

La capture du portail Azure ci-dessous montre les métriques de l’API de production sur 24 heures le 6 décembre 2026. Le classeur affiche 612 requêtes HTTP, un maximum de 0 redémarrage et une mémoire moyenne de 165,24 Mo.

![Classeur Azure Monitor CivicLens avec les trois graphiques de supervision sur 24 heures](figures/classeur-azure-monitor.png)

Le relevé ci-dessous détaille une heure de mesures extraites de l’API Azure Monitor.

![Relevé de la dernière heure des métriques Azure Monitor](figures/supervision-azure.png)

## 8. Analyse des coûts

Estimation de démonstration en USD hors taxes sur 730 heures, avec 1 Gio de photos, des volumes faibles de données et de requêtes, 20 heures-réplique d’API en activité, et un worker permanent de 0,25 vCPU et 0,5 Gio. Les prix de référence proviennent du [catalogue Azure Retail Prices](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices) et de la [tarification Azure Container Apps](https://azure.microsoft.com/en-us/pricing/details/container-apps/).

| Poste | Hypothèse | USD / mois |
|---|---|---:|
| Trois points de terminaison privés Storage | 3 × 730 h × 0,01 USD, hors trafic | 21,90 |
| Trois zones DNS privées | 3 × 0,50 USD, hors requêtes | 1,50 |
| Registre Basic | 30 jours × 0,1666 USD, volume compris dans le forfait | 5,00 |
| API Container Apps | 20 h actives à 0,25 vCPU et 0,5 Gio, avant franchise | 0,54 |
| Worker Container Apps | 730 h au tarif inactif ou au tarif actif, avant franchise | 5,91 à 19,71 |
| Stockage, trafic privé et opérations | 1 Gio Blob, état Terraform, faible trafic Table et Queue | Moins de 1,00 |
| Vision, Translator, Key Vault et supervision | Offres F0 respectées, faible collecte de journaux, trois alertes métriques dans le premier palier | Moins de 1,00 |

Le socle chiffré représente **environ 35 à 51 USD par mois**, avant franchises et crédit étudiant. Le groupe de ressources géré par Azure contient aussi une IP publique Standard et un Load Balancer Standard. Le coût effectif de ces ressources, les sorties Internet et d’éventuels dépassements de forfait sont à confirmer dans Cost Management. Les points privés constituent le premier poste fixe. Il s’agit d’une estimation, la facture et le solde de crédit peuvent différer.

## 9. Limites et enseignements

Les deux premières tentatives de publication depuis l’agent ACR ont rencontré une erreur de résolution DNS pendant l’envoi. La publication depuis GitHub Actions a ensuite été vérifiée dans ACR. Azure a requis un sujet OIDC incluant les identifiants immuables de l’organisation du dépôt et du dépôt.

Le test Edge en largeur mobile a vérifié l’ouverture d’une fiche fictive et le chargement de sa photo. Le dépôt d’une photo réelle créditée, sans note initiale, a déclenché l’analyse. Une description Azure Vision est apparue dans le suivi. L’ajout d’une note après l’analyse, la publication volontaire sur la carte et l’ouverture de la photo par son point ont fonctionné. Après retrait, le point a disparu et l’URL publique de la photo a renvoyé HTTP 404. La prise en charge et la résolution sont apparues dans l’historique citoyen. Un appel de l’API de gestion sans code a renvoyé HTTP 401.

Le test de la version finale a aussi vérifié le filtre Roubaix, l’agrandissement de la photo, l’affichage de la période de 30 jours et la présence de la description traduite en français avec accès à l’original. Une confirmation répétée depuis le même navigateur a été refusée comme doublon. Le gestionnaire a masqué la fiche, et sa photo publique a renvoyé HTTP 404 jusqu’à la levée du masquage. Le signalement de test a ensuite été retiré de la carte et résolu.

### Démonstration avec dix signalements

Le scénario Edge a créé dix fiches dans dix communes, en alternant mobile et ordinateur. Cinq fiches ont reçu une note avant l’envoi et cinq après l’analyse. Les dix ont produit une description française, une photo consultable et un lien de suivi privé. Le scénario a vérifié le refus d’un fichier non image, le refus de l’accès gestion anonyme ou avec un code erroné, la lecture de la photo par un opérateur, le masquage réversible et le refus d’une transition directe de « Nouveau » à « Résolu ». Les fiches sont identifiées comme fictives et exclues des statistiques réelles.

| État après le test | Nombre | Où consulter les fiches |
|---|---:|---|
| Nouveau | 6 | Carte publique et gestion |
| En cours | 3 | Carte publique et gestion |
| Résolu | 1 | Gestion et suivi citoyen |

La revue a montré que l’espace de gestion ne permettait pas de consulter la photo avant de masquer une fiche. Un aperçu protégé a été ajouté et validé. Le scénario attend maintenant la réponse du serveur avant de vérifier la publication sur la carte afin d’éviter de confondre deux confirmations successives.

Azure Vision renvoie la description d’origine en anglais. Le worker utilise Azure Translator pour fournir une version française et conserve l’original. Si la traduction est indisponible, la version originale reste affichable. Les anciennes fiches ne sont pas retraitées automatiquement. La gravité est déclarée par le citoyen. Les statistiques sont limitées à 500 fiches publiées et le délai médian utilise les dates réellement enregistrées. Les confirmations s’appuient sur un identifiant de navigateur et évitent les doublons ordinaires. Elles ne constituent pas une identité vérifiée. Le gestionnaire peut masquer une fiche et sa photo sans perdre le suivi privé.

Le test de déploiement a été réalisé progressivement sur la production, avec convergence Terraform vérifiée. Un second environnement complet n’a pas été recréé en parallèle, compte tenu du quota disponible et du coût fixe des points privés. Le rapport et les dépôts sont accessibles publiquement. Leur remise au professeur reste une étape de l’équipe.

## 10. Annexes

- [Dépôt application](https://github.com/Ksyl25/civiclens-app)
- [Procédure de redéploiement depuis zéro](../README.md#redéployer-depuis-zéro) et [instructions de suppression](../README.md#exploitation)
- [Application publique](https://ca-civiclens-api.mangohill-908d262a.francecentral.azurecontainerapps.io/)
- [Publication de la version utilisée pour les dix signalements](https://github.com/Ksyl25/civiclens-app/actions/runs/47658201842)
- [Script de vérification du parcours citoyen](../tests/smoke-citizen.ps1)
- [Script de vérification dans le navigateur](../tests/smoke-browser.py)
- [Scénario de création et de gestion des dix fiches](../tests/seed-demo-browser.py)
