# Slide 1 – Introduction et contexte du projet

**Titre : Cloud Penetration Testing: IAM and Cloud Services Security Audit on Azure**

### Axes de la slide
- Évolution de l'utilisation du Cloud Computing.
- Migration des entreprises vers les infrastructures Cloud.
- Importance de la sécurité des ressources et des données.
- Présentation de notre projet sur Microsoft Azure.

### Speech

« Aujourd'hui, le Cloud Computing occupe une place très importante dans les systèmes informatiques des entreprises. Il permet de stocker des données, d'héberger des applications et d'utiliser des ressources informatiques à distance.

Cependant, cette évolution présente également de nouveaux défis en matière de cybersécurité. Une mauvaise configuration d'un service Cloud ou une mauvaise gestion des permissions peut exposer des données sensibles et compromettre toute une infrastructure.

C'est dans ce contexte que s'inscrit notre projet, qui consiste à réaliser un audit de sécurité et des tests d'intrusion sur une infrastructure Cloud déployée sur Microsoft Azure.

Notre objectif est d'étudier les risques, de détecter les vulnérabilités et de proposer des mesures de sécurisation. »

---

# Slide 2 – Problématique et objectifs

### Problématique

**Comment identifier et exploiter les mauvaises configurations d'une infrastructure Cloud Azure, puis mettre en place des mesures de sécurité efficaces pour protéger les ressources, les identités et les données sensibles ?**

### Axes de la slide

**Objectifs du projet :**
- Identifier les mauvaises configurations des services Azure.
- Évaluer les risques liés aux identités et aux permissions (IAM).
- Réaliser un audit automatisé avec Prowler.
- Compléter l'audit par un test d'intrusion manuel.
- Corriger les vulnérabilités avec Terraform.
- Vérifier l'efficacité des corrections par un nouvel audit.

### Speech

« À partir de ce contexte, nous avons identifié une problématique principale : comment garantir la sécurité d'une infrastructure Cloud lorsque certaines ressources sont mal configurées ou disposent de permissions excessives ?

En effet, une entreprise peut utiliser des services Cloud performants, mais une simple erreur de configuration peut permettre à une personne non autorisée d'accéder à des informations sensibles.

Pour répondre à cette problématique, nous avons choisi de simuler l'environnement informatique d'une petite entreprise.

Notre travail consiste donc à créer volontairement un environnement vulnérable, à réaliser un audit et un test d'intrusion, puis à corriger les problèmes identifiés.

Enfin, nous allons comparer les résultats avant et après la sécurisation afin de mesurer l'efficacité de notre travail. »

---

# Slide 3 – Architecture de l'infrastructure Azure

### Axes de la slide

- **Cloud Provider :** Microsoft Azure.
- **Subscription :** Azure for Students.
- **Region :** France Central.
- **Infrastructure as Code :** Terraform.
- **Network :** Virtual Network, Subnet et NSG.
- **Compute :** Ubuntu 24.04 Virtual Machine avec Nginx.
- **Storage :** Azure Storage Accounts.
- **Database :** Azure SQL Database.
- **Security :** Key Vault et Managed Identities.
- **Monitoring :** Log Analytics et Budget Alerts.

### Speech

« Pour mettre en pratique notre travail, nous avons commencé par construire une infrastructure Cloud sur Microsoft Azure, en utilisant une souscription Azure for Students.

Le déploiement des ressources a été réalisé avec Terraform, qui est un outil d'Infrastructure as Code permettant d'automatiser la création et la gestion des ressources.

Notre architecture est organisée autour d'un réseau virtuel contenant une machine virtuelle Ubuntu 24.04 qui héberge un serveur Web Nginx.

Nous avons également déployé deux comptes de stockage, une base de données Azure SQL et un Key Vault pour gérer les informations sensibles.

Enfin, nous avons intégré les Managed Identities pour gérer les accès aux différents services sans avoir besoin de stocker des mots de passe.

Cette architecture représente l'environnement d'une petite entreprise que nous avons appelée Atlas Retail. »

---

# Slide 4 – Fonctionnement normal de l'infrastructure

### Axes de la slide

1. Accès des visiteurs au site Web.
2. Administration avec Terraform et Azure CLI.
3. Connexion SSH pour la maintenance.
4. Authentification de l'application via Managed Identity.
5. Récupération des secrets et accès aux données.
6. Maintenance avec id-automation.
7. Surveillance avec Log Analytics et les alertes.

### Speech

« Avant de réaliser les tests de sécurité, il est important de comprendre comment notre infrastructure fonctionne normalement.

Tout d'abord, les visiteurs accèdent au site Web depuis Internet. Les requêtes sont reçues par le serveur Nginx installé sur notre machine virtuelle.

De son côté, l'équipe d'administration utilise Terraform et Azure CLI pour gérer et déployer les ressources. Elle peut également accéder à la machine virtuelle par SSH pour effectuer les opérations de maintenance.

Un point important concerne l'authentification de l'application. Nous utilisons une Managed Identity appelée id-web.

L'application demande un jeton d'accès au service IMDS d'Azure. Ce jeton lui permet d'accéder aux ressources autorisées, notamment au stockage, au Key Vault et à la base de données.

Nous avons également une identité id-automation, utilisée temporairement pour les opérations de maintenance.

Ce fonctionnement constitue la base de notre infrastructure avant l'évaluation de sa sécurité. »

---

# Slide 5 – Audit automatisé avec Prowler

### Axes de la slide

- Présentation de Prowler.
- Audit de sécurité de l'infrastructure Azure.
- Vérification du benchmark CIS Azure 4.0.
- Identification des problèmes par niveau de gravité.

**Résultats du premier audit :**

| Indicateur | Résultat |
|---|---:|
| Checks Passed | 25 |
| Checks Failed | 75 |
| Critical | 2 |
| High | 30 |
| Medium | 40 |
| Low | 3 |
| CIS Failed | 45 / 96 |

### Speech

« Une fois l'infrastructure déployée, nous avons commencé par réaliser un audit automatisé à l'aide de Prowler.

Prowler est un outil open source qui permet d'analyser les configurations Cloud et de vérifier leur conformité avec des référentiels de sécurité, notamment CIS.

Après avoir lancé notre premier audit sur l'environnement vulnérable, nous avons obtenu 75 contrôles échoués contre seulement 25 contrôles réussis.

Parmi ces résultats, nous avons identifié deux problèmes critiques et trente problèmes de niveau élevé.

Nous avons également constaté que 45 exigences du benchmark CIS Azure 4.0 n'étaient pas respectées sur un total de 96.

Ces résultats montrent que notre infrastructure présente plusieurs faiblesses au niveau de la configuration réseau, du stockage et de la gestion des identités.

Cependant, un audit automatisé ne permet pas toujours de détecter les interactions entre plusieurs permissions. C'est pourquoi nous avons poursuivi avec un pentest manuel. »

---

# Slide 6 – Test d'intrusion manuel (Manual Pentest)

### Axes de la slide

- Scénario d'attaque externe sans identifiants.
- Identification des informations exposées.
- Accès initial à la machine virtuelle.
- Analyse des permissions des Managed Identities.
- Risque d'escalade de privilèges.
- Accès aux données sensibles.

### Speech

« Après l'audit automatisé, nous avons réalisé un test d'intrusion manuel afin d'évaluer l'impact réel des vulnérabilités.

Le scénario commence avec un attaquant externe qui ne possède aucun identifiant.

Nous avons découvert que certaines informations sensibles étaient accessibles publiquement, notamment des fichiers contenant des informations permettant d'accéder au serveur.

Ensuite, nous avons étudié les permissions des Managed Identities.

Nous avons identifié une mauvaise configuration particulièrement importante : une identité disposait de permissions excessives permettant d'attacher une autre identité possédant des privilèges élevés.

Cela créait un risque d'escalade de privilèges.

Dans notre environnement vulnérable, cette chaîne pouvait conduire à un contrôle complet du groupe de ressources et à l'accès aux données des clients.

Ce test a démontré que les mauvaises configurations IAM peuvent représenter un risque majeur pour la sécurité Cloud. »

---

# Slide 7 – Hardening et validation de la sécurité

### Axes de la slide

**1. Sécurisation de l'infrastructure**
- Restriction des accès réseau.
- Stockage privé et désactivation de l'accès public.
- Sécurisation de Key Vault avec RBAC.
- Authentification Entra ID pour SQL.
- Application du principe du moindre privilège.
- Activation du chiffrement et du monitoring.
- Mise en place de 12 alertes de sécurité.

**2. Vérification après correction**

| Indicateur | Avant | Après |
|---|---:|---:|
| Prowler Failed | 75 | 0 |
| Prowler Passed | 25 | 69 |
| CIS Failed | 45 | 0 |
| MITRE ATT&CK Failed | 13 | 0 |

### Speech

« Après avoir identifié les différentes vulnérabilités, nous sommes passés à la phase de sécurisation, appelée Hardening.

Nous avons réalisé les corrections directement dans les fichiers Terraform afin de pouvoir reconstruire une infrastructure sécurisée de manière reproductible.

Nous avons commencé par restreindre les accès réseau, rendre les conteneurs de stockage privés et renforcer les permissions de Key Vault.

Nous avons également appliqué le principe du moindre privilège aux Managed Identities, afin que chaque identité possède uniquement les autorisations nécessaires.

Pour renforcer davantage la sécurité, nous avons activé le chiffrement, la journalisation et douze alertes de sécurité.

Une fois les corrections appliquées, nous avons relancé Prowler et répété les tests précédents.

Les résultats montrent une amélioration importante : nous sommes passés de 75 contrôles échoués à zéro contrôle échoué, et de 45 exigences CIS non respectées à zéro.

Il faut toutefois préciser que certains résultats ont été classés comme Muted, car ils correspondent à des limitations de notre souscription ou à des services payants que nous n'avons pas déployés.

Ces résultats confirment l'efficacité des mesures de sécurisation sur les contrôles que nous pouvions corriger. »

---

# Slide 8 – Conclusion et perspectives

### Axes de la slide

**Conclusion :**
- Identification des mauvaises configurations Cloud.
- Importance de la gestion des identités et des permissions.
- Complémentarité entre audit automatisé et pentest manuel.
- Sécurisation avec Terraform.
- Validation des corrections par un deuxième audit.

**Perspectives :**
- Renforcer davantage la supervision.
- Intégrer des mécanismes de détection avancés.
- Automatiser les audits de sécurité.
- Étendre les tests à d'autres services Cloud.

### Speech

« Pour conclure, ce projet nous a permis de comprendre les risques liés aux mauvaises configurations dans les environnements Cloud.

Nous avons constaté que la gestion des identités et des permissions représente un élément essentiel de la sécurité.

Nous avons également montré que les outils automatisés comme Prowler sont nécessaires, mais qu'ils doivent être complétés par des tests d'intrusion manuels.

Grâce à Terraform, nous avons pu corriger les vulnérabilités et reproduire une infrastructure plus sécurisée.

Enfin, le deuxième audit nous a permis de vérifier les résultats de nos corrections.

Comme perspectives, nous pouvons envisager d'améliorer davantage la supervision, d'automatiser les audits et d'étendre notre travail à d'autres services Cloud.

Merci pour votre attention. »