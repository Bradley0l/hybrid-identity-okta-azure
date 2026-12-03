# Hybrid Identity — Active Directory + Okta (+ Azure)

Lab de cybersécurité : montage d'une **identité hybride d'entreprise**. Un annuaire Active Directory on-premises est relié à **Okta** (fournisseur d'identité cloud) pour le SSO et la MFA, puis les journaux AD et Okta sont centralisés dans un SIEM pour détecter les attaques.

> Build réalisé en local sous **VMware Workstation** (l'AD simule le domaine on-premises d'une entreprise). Les phases cloud (SIEM) s'appuieront sur Azure, ou sur des équivalents locaux. L'application de démonstration OIDC tourne en Flask sur le poste.
>
> 📸 Captures illustrant chaque phase ci-dessous ; la galerie complète de la construction est dans [`docs/gallery/`](docs/gallery/GALLERY.md).

---

## Objectif

Démontrer les compétences clés d'un **Security Architect** orienté IAM :

- IAM hybride : AD comme source de vérité, Okta comme IdP cloud, délégation d'authentification
- Automatisation PowerShell : création de l'annuaire, OU, groupes RBAC, scénarios Joiner/Mover/Leaver
- Fédération OIDC, autorisation centralisée au niveau de l'IdP
- Administration à distance sécurisée (OpenSSH, pare-feu au moindre privilège)
- Détection : corrélation des journaux AD + Okta, règles de détection

## Architecture

```mermaid
flowchart LR
    U([Utilisateur]) -->|1 - ouvre app| APP["App OIDC Flask<br/>localhost:8000"]
    APP -->|2 - OIDC Auth Code| OKTA["Okta<br/>Universal Directory"]
    OKTA <-->|delegation auth<br/>443 sortant| AGENT["Agent Okta AD"]
    AGENT --- DC["vm-dc01<br/>AD DS + DNS<br/>andre.lab"]
    DC -->|Azure Arc + AMA| SENT["Microsoft Sentinel<br/>law-andre-siem"]
    OKTA -.->|System Log API<br/>en attente| SENT
    SENT -->|regles KQL| INC["Incidents<br/>brute-force / priv-esc / kerberoasting"]
```

| Composant | Rôle | Hébergement |
| --- | --- | --- |
| `vm-dc01` | Contrôleur de domaine `andre.lab` (AD DS + DNS) + agent Okta AD | VMware (local) |
| Tenant Okta | Universal Directory, délégation d'auth, politiques d'accès | Cloud (Okta Integrator Free) |
| App OIDC (Flask) | Application protégée par Okta (SSO), réservée à `GG_IT` | Poste local (`localhost:8000`) |
| SIEM | Collecte et détection (AD + Okta) | Microsoft Sentinel (Azure) |

L'agent Okta n'ouvre **aucun port entrant** vers l'AD : connexions sortantes en 443 uniquement. L'utilisateur ouvre l'app, est redirigé vers Okta, s'authentifie avec son mot de passe AD, puis revient sur l'app.

## Progression

- [x] **Phase 1 — Infrastructure.** VM Windows Server 2025 sous VMware.
- [x] **Phase 1b — Administration à distance.** OpenSSH, pare-feu sur le seul port 22.
- [x] **Phase 2a — Contrôleur de domaine.** Forêt `andre.lab` (NetBIOS `ANDRE`), DNS intégré.
- [x] **Phase 2b — Annuaire.** OU, groupes RBAC, 4 utilisateurs par script ; audit avancé.
- [x] **Phase 3 — Intégration Okta.** Agent AD, import, délégation d'authentification.
- [x] **Phase 4 — SSO OIDC.** App Flask protégée par Okta, accès restreint à `GG_IT`.
- [x] **Phase 5 — Cycle de vie (JML).** Joiner / Mover / Leaver pilotés depuis l'AD, reflétés dans Okta.
- [ ] **Phase 6 — Détection (Sentinel).** *(en cours)* Sentinel activé + collecte des logs AD (Arc + AMA) ; reste : connecteur Okta et règles KQL.
- [ ] **Phase 7 — Durcissement.** *(en cours)* Remédiation des attaques détectées (lockout, AES, tiering) ; reste MFA obligatoire + nettoyage final.

---

## Phase 1 — Infrastructure (fait)

VM créée sous VMware en évitant l'installation automatique (*Easy Install*) : *I will install the OS later*, Windows Server 2025, 60 Go / 4 Go RAM / 2 vCPU, disquette `autoinst.flp` retirée (cause de l'échec initial), démarrage EFI sur le lecteur CD.

## Phase 1b — Administration à distance par SSH (fait)

```powershell
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd ; Set-Service sshd -StartupType Automatic
New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server' `
  -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 -Profile Any
```

**Leçon** : `Test-NetConnection localhost -Port 22 = True` mais connexion distante en *timeout* = pare-feu (paquet bloqué), pas un service arrêté (*refused*). La commande `ssh` se lance depuis le poste hôte ; la session SSH ouvre un **cmd**, taper `powershell` pour les cmdlets.

## Phase 2a — Contrôleur de domaine (fait)

Script : [`ad/01-Install-ADDS.ps1`](ad/01-Install-ADDS.ps1) — `Install-ADDSForest -DomainName "andre.lab" -DomainNetbiosName "ANDRE" -InstallDns`.

## Phase 2b — Annuaire (fait)

Script : [`ad/02-Populate-AD.ps1`](ad/02-Populate-AD.ps1). OU sous `OU=ANDRE` (Users, Groups, ServiceAccounts, Disabled) ; groupes `GG_IT`, `GG_Finance`, `GG_RH`, `GG_Ventes`, `GG_Okta_Sync` ; 4 utilisateurs (Alice/IT, Bob/Finance, Carla/RH, David/Ventes). Audit avancé via `auditpol`.

**Leçon** : `New-ADUser` active par défaut *« changer le mot de passe à la prochaine connexion »*, ce qui fait **échouer la délégation d'auth Okka** (« Mauvaise requête »). Toujours ajouter `-ChangePasswordAtLogon $false` (ou `-PasswordNeverExpires`).

![4 utilisateurs et groupes RBAC créés par script](docs/screenshots/02-ad-populate.png)

## Phase 3 — Intégration Okta (fait)

Tenant **Okta Integrator Free** (`integrator-7632341.okta.com`). Agent Okta AD 3.24 installé sur le DC, annuaire `andre.lab` importé (utilisateurs de `OU=Users,OU=ANDRE`, groupes de `OU=Groups,OU=ANDRE`, format UPN). *Full import* → 4 utilisateurs + 5 groupes, activés. Délégation d'authentification en place (Okta vérifie le mot de passe dans l'AD, rien de copié dans le cloud).

![Agent Okta AD opérationnel sur le contrôleur de domaine](docs/screenshots/03-okta-agent-operational.png)

![Les 4 utilisateurs AD importés et actifs dans Okta](docs/screenshots/03-okta-users-imported.png)

### Dépannage marquant (notes pour entretien)

- **L'agent doit tourner sur Windows Server**, pas sur le poste client : l'installeur sur Windows 11 échoue (*« Windows 10 detected, not supported »*). Transfert par `scp` puis exécution sur la VM.
- **Faute de frappe `investigator` vs `integrator`** : l'agent tapait sur une mauvaise org → *« Unable to sign in »* sans **aucune trace dans le System Log** de la bonne org. Ce vide dans le journal a été l'indice décisif.
- **Horloge de la VM décalée** (restée éteinte 2 jours, fuseau sur US Pacific) : les jetons de session Okta étant horodatés, la MFA rebouclait à l'infini sur la VM. Corrigé avec `w32tm /resync` + `Set-TimeZone`.
- **MFA admin non enrôlée** : chaque action sensible forçait un enrôlement (par défaut vers Okta Verify Desktop, cul-de-sac) ; débloqué via l'activation par appareil.
- **Diagnostic par le System Log** (*Reports → System Log*, champ *Reason*) : l'outil clé pour distinguer un mauvais mot de passe d'un problème réseau/DNS.

## Phase 4 — SSO OIDC sur une application (fait)

Application de démonstration en **Flask** ([`app-oidc/`](app-oidc/)) : elle ne gère aucun mot de passe, délègue la connexion à Okta (Authorization Code flow via Authlib), et affiche les claims du jeton d'ID. Lancée en local sur `http://localhost:8000`.

**Configuration Okta** :

- App *OIDC → Web Application* `andre-lab-demo` : redirect `http://localhost:8000/authorize`, sign-out `http://localhost:8000/`.
- **Affectation limitée au groupe `GG_IT`** : c'est ici que se joue le contrôle d'accès.
- Serveur d'autorisation **default** (`/oauth2/default`) : claim `groups` ajouté, + une **politique d'accès** avec une règle (sans quoi aucun jeton n'est émis).

**Décision d'architecture — autorisation centralisée à l'IdP.** Le claim `groups` du serveur `default` ne remonte pas les groupes AD importés (il ne renvoie que `Everyone`, confirmé via l'outil *Token Preview* d'Okta — limitation connue des groupes d'annuaire fraîchement importés sur ces orgs). Plutôt que de contourner, l'app s'appuie sur **l'affectation de l'app à `GG_IT` côté Okta** : Okta ne délivre un jeton qu'aux membres du groupe, donc tout utilisateur qui atteint l'app est déjà autorisé. C'est la bonne pratique (autorisation gérée par l'IdP, l'app fait confiance à sa décision).

**Preuve du contrôle d'accès** :

| Utilisateur | Groupe | Résultat |
| --- | --- | --- |
| Alice Martin | GG_IT | **Accès accordé** — authentifiée via l'AD, voit l'app et ses claims |
| Bob Diallo | Finance | **`access_denied`** par Okta — authentifié mais non affecté à l'app |

![Page d'accueil de l'app de démo OIDC](docs/screenshots/04-app-home.png)

![Alice authentifiée mais refusée (403) : pas encore membre de GG_IT](docs/screenshots/04-access-denied.png)

![Après ajout à GG_IT : accès autorisé, claims du jeton OIDC affichés](docs/screenshots/04-access-granted.png)

### Dépannage marquant (phase 4)

- **`invalid_scope`** : l'app demandait le scope `groups`, qui n'existe pas sur le serveur `default` (les groupes y sont un *claim*, pas un *scope*). Retiré du scope.
- **« L'évaluation de la politique a échoué »** : le serveur `default` n'avait aucune **politique d'accès** → il faut une politique **et** une règle pour qu'un client obtienne un jeton.
- **SSO collant** : `/logout` de l'app ne ferme pas la session Okta → pour tester un autre utilisateur, se déconnecter d'Okta directement ou fermer toute la fenêtre privée.

### Raccourcis de lab à corriger en production

- Agent Okta **sur le DC** (en prod : serveur membre dédié, ≥ 2 agents pour la HA).
- **MFA globale sur *Facultatif*** le temps du lab — à repasser sur *Obligatoire*.
- App OIDC en **serveur de dev Flask** sur `localhost` — en prod : WSGI (gunicorn), HTTPS, secret hors du dépôt.

---

## Phase 5 — Cycle de vie des identités : Joiner / Mover / Leaver (fait)

Le cœur de l'IAM : les accès suivent l'emploi, et **tout est piloté depuis l'AD** — Okta ne fait que refléter l'état de l'annuaire (délégation d'authentification + import de la phase 3).

Scénario joué sur l'utilisatrice de test **Emma Sow**, scripts dans [`ad/`](ad/) :

| Étape | Script | Action AD | Effet sur les accès |
| --- | --- | --- | --- |
| **Joiner** | [`03a-Joiner.ps1`](ad/03a-Joiner.ps1) | Création du compte dans `GG_Ventes` | Compte actif, authentifié via l'AD, **mais pas d'accès à l'app** (réservée à `GG_IT`) |
| **Mover** | [`03b-Mover.ps1`](ad/03b-Mover.ps1) | `Move-ADObject` + passage dans `GG_IT` | **Accès à l'app accordé automatiquement**, sans toucher à Okta |
| **Leaver** | [`03c-Leaver.ps1`](ad/03c-Leaver.ps1) | `Disable-ADAccount` + sortie des groupes | **Accès révoqué partout** — le compte désactivé ne peut plus s'authentifier |

Script combiné : [`03-JML-Scenarios.ps1`](ad/03-JML-Scenarios.ps1).

**Point clé** : aucune action manuelle dans Okta. L'AD reste la source de vérité — ajouter ou retirer un utilisateur d'un groupe suffit à ouvrir ou fermer ses accès applicatifs (provisioning piloté par l'annuaire / les RH).

**Joiner** — Emma arrive aux Ventes (`GG_Ventes`, pas d'accès à l'app) :

![Emma Sow dans GG_Ventes après le Joiner](docs/screenshots/05-joiner-emma-ventes.png)

**Mover** — Emma passe à l'IT (`GG_IT`), l'accès suit automatiquement :

![Emma Sow passée dans GG_IT après le Mover](docs/screenshots/05-mover-emma-it.png)

**Leaver** — Emma part : compte désactivé, accès révoqués partout :

![Emma Sow désactivée dans Okta après le Leaver](docs/screenshots/05-leaver-emma-disabled.png)

### MFA (note)

MFA Okta Verify activée puis repassée sur **Facultatif** le temps du lab (voir *Raccourcis*). Le *number challenge* (anti-MFA-fatigue) est prévu au durcissement (phase 7).

---

## Phase 6 — Détection des menaces avec Microsoft Sentinel (en cours)

Faire remonter les logs de sécurité AD (puis Okta) dans un SIEM cloud pour écrire des règles de détection.

### 6a — Socle Sentinel (fait)

Script : [`siem/01-azure-foundation.ps1`](siem/01-azure-foundation.ps1). Resource group `rg-hybrid-siem`, espace Log Analytics `law-andre-siem` (France Central), Sentinel activé (essai 31 j, 10 Go/j gratuits).

![Microsoft Sentinel activé sur l'espace law-andre-siem](docs/screenshots/06a-sentinel-enabled.png)

### 6b — Collecte des logs AD (fait)

Le DC on-premises (VMware) est rattaché à Azure via **Azure Arc**, puis ses events de sécurité sont collectés par l'**agent Azure Monitor (AMA)** et routés vers Sentinel.

Script : [`siem/02-deploy-ama-dcr.ps1`](siem/02-deploy-ama-dcr.ps1) —
1. Agent **AMA** poussé sur la machine Arc.
2. **DCR** `dcr-win-security-events` : stream `Microsoft-SecurityEvent`, requête `Security!*` → table **`SecurityEvent`**.
3. **Association** DCR ↔ DC.

**Pourquoi un service principal pour Arc.** L'onboarding interactif (device-code) échouait avec *« Accès impossible — vous n'êtes pas autorisé »* : limitation d'un compte personnel (Gmail) sur Azure for Students. Résolu avec un **service principal** au rôle minimal *Azure Connected Machine Onboarding*, limité au resource group (`az ad sp create-for-rbac`) — aussi la bonne pratique en prod (secret à régénérer après le lab, jamais dans le dépôt).

**Pourquoi la CLI plutôt que le connecteur.** Les tuiles de connecteur *AMA par appareil* sont **dépréciées** dans Sentinel ; la collecte se déploie désormais en DCR (CLI/ARM). On vise la table `SecurityEvent` (et non `Event`), celle qu'interrogent les règles de détection AD.

![Agent Azure Monitor (AMA) installé sur la machine Arc](docs/screenshots/06b-ama-installed.png)

![Les events de sécurité AD remontent dans la table SecurityEvent](docs/screenshots/06b-securityevent-ingestion.png)

### Dépannage marquant (phase 6)

- **`HCRP400 : machine not connected to Azure`** à l'install de l'AMA : le service **`himds`** (lien Arc ↔ Azure) était **arrêté** après un plantage. `Start-Service himds` + **démarrage automatique** → `azcmagent show` repasse à *Connected*.
- **Hang de l'onboarding Arc** (bloqué sur *Installing agent package*) : VM à 4 Go de RAM saturée (DC + DNS + agents en même temps). Contournement : install manuelle du MSI (plus légère que le script complet) ; correctif de fond : passer la VM à 6 Go.

### 6c — Connecteur Okta (configuré, ingestion en attente)

Pour couvrir le **plan d'identité cloud**, installation de la solution **Okta Single Sign-On** (Content Hub) et configuration du connecteur **codeless (CCF / `OktaSSOv2`)** avec le domaine `https://integrator-7632341.okta.com` et un **token API Okta** (créé côté admin Okta ; restreint à aucune IP car le connecteur appelle depuis le cloud Azure).

> **Choix du connecteur** : la version *codeless (CCP)* et non celle *via Azure Functions*, cette dernière reposant sur la *HTTP Data Collector API* en voie de dépréciation.

**Blocage rencontré (documenté honnêtement).** Au moment du *Connect*, le déploiement ARM sous-jacent du connecteur renvoie de façon répétée une erreur **`x-ms-failure-cause: gateway`** (502/504 backend Azure), sur l'ancienne comme sur la nouvelle page de connecteurs. Ce n'est **pas** une erreur de configuration (un token/domaine invalide donnerait 401/403) mais une **indisponibilité transitoire du backend de déploiement Azure**. Le token et le domaine sont prêts ; le *Connect* est à relancer tel quel une fois le backend rétabli.

La solution apporte aussi **9 règles d'analyse Okta prêtes à l'emploi** (MFA Fatigue, Rare MFA Operations, Admin privilege granted, connexions depuis plusieurs localisations…), à activer dès que la table `OktaSSO` se remplira.

### 6d — Règles de détection (fait)

Trois règles d'analyse planifiées, créées dans le **portail Defender** (expérience SecOps unifiée Sentinel + Defender XDR). Requêtes versionnées dans [`siem/detections/`](siem/detections/).

| Règle | EventID | MITRE | Gravité | Test déclencheur |
| --- | --- | --- | --- | --- |
| **Brute-force / Password spray** | 4625 | T1110 Brute Force | Medium | 10 échecs de connexion sur `alice.martin` → incident |
| **Ajout à un groupe privilégié** | 4728 / 4732 / 4756 | T1098 Account Manipulation | High | ajout d'un compte Finance à *Domain Admins* → incident |
| **Kerberoasting** | 4769 (RC4 / 0x17) | T1558.003 Kerberoasting | High | demande de ticket TGS RC4 sur un SPN de service → incident |

Chaque règle **mappe des entités** (compte, hôte, IP) pour enrichir l'incident et en crée un automatiquement dès qu'elle renvoie un résultat.

![Requête KQL de détection brute-force : 10 échecs détectés](docs/screenshots/06d-bruteforce-kql.png)

![Les 3 règles de détection actives dans le portail Defender](docs/screenshots/06d-analytics-rules.png)

![Incidents générés automatiquement par les règles](docs/screenshots/06d-incidents.png)

![Graphe d'attaque de l'incident Kerberoasting (compte, hôte, IP corrélés)](docs/screenshots/06d-kerberoasting-attackgraph.png)

**Leçon tuning — réduction du bruit.** Les premières exécutions ont généré **5 incidents identiques** pour une seule attaque : la règle tournait toutes les 5 min mais analysait la **dernière heure**, re-déclenchant sur les mêmes events à chaque passage. Correctif appliqué : aligner la fenêtre (*lookback*) sur la fréquence (**5 min / 5 min**), chaque event n'étant alors évalué qu'une fois. En production : règles **NRT** (near-real-time) ou **regroupement / suppression d'alertes**.

**Astuce KQL — parser le XML brut.** Les champs spécifiques du 4769 (type de chiffrement, SPN) ne sont pas parsés en colonnes dédiées sur cet espace de travail. Récupérés directement dans le champ `EventData` (XML) via `extract(@'<Data Name="…">([^<]+)</Data>', 1, EventData)`. Savoir aller chercher une donnée absente du schéma dans l'event brut est une compétence SOC concrète.

### Reste à faire (phase 6)

- Relancer le **Connect** du connecteur Okta (blocage backend Azure, cf. 6c), puis activer les règles Okta (**MFA fatigue**, etc.).
- Phase 7 : durcissement + nettoyage (dont retrait du compte `svc-sql` et des accès de test).

---

## Phase 7 — Durcissement : fermer la boucle (en cours)

Chaque attaque détectée en phase 6 est corrigée **à la source** — la démarche *purple team* : détecter **et** remédier. Script : [`ad/06-hardening.ps1`](ad/06-hardening.ps1).

| Attaque détectée | Remédiation appliquée | Principe |
| --- | --- | --- |
| Brute-force (4625) | **Verrouillage de compte** : 5 échecs → verrou 15 min | Bloque l'attaque *en live*, là où la détection ne fait qu'alerter après coup |
| Kerberoasting (4769 RC4) | **RC4 retiré → AES** (`msDS-SupportedEncryptionTypes=24`) + mot de passe aléatoire 30 car. sur `svc-sql` | Tickets non crackables hors-ligne. *En prod : **gMSA** (mot de passe 120 car. roté automatiquement)* |
| Élévation de privilèges | **Retrait du compte de test de *Domain Admins*** | **Tiering** : un compte métier n'entre jamais en Tier 0 (DC / Domain Admins) |

**MFA Okta repassée en Obligatoire** (prompt à chaque connexion), refermant le dernier raccourci de lab. Reste : nettoyage final des comptes de test avant une publication publique.

![Durcissement appliqué : verrouillage de compte (5) et chiffrement AES (24)](docs/screenshots/07-hardening.png)

---

## Structure du repo

```
hybrid-identity-okta-azure/
├── README.md
├── .gitignore
├── docs/
│   ├── screenshots/               # captures illustrant le README
│   └── gallery/                   # toutes les captures publiables + GALLERY.md
├── ad/
│   ├── 01-Install-ADDS.ps1
│   ├── 02-Populate-AD.ps1
│   ├── 03-JML-Scenarios.ps1        # + 03a/03b/03c (Joiner/Mover/Leaver)
│   ├── 04-kerberoast-setup.ps1     # compte de service kerberoastable (demo)
│   ├── 05-kerberoast-simulate.ps1  # simulation de l'attaque
│   └── 06-hardening.ps1            # durcissement (phase 7)
├── app-oidc/                       # app de demo OIDC (Flask)
│   ├── app.py
│   ├── requirements.txt
│   ├── .env.example                # (.env reel ignore par git)
│   └── templates/
└── siem/                           # Sentinel : socle + collecte + detections
    ├── 01-azure-foundation.ps1
    ├── 02-deploy-ama-dcr.ps1
    └── detections/                 # requetes KQL des regles d'analyse
        ├── 01-brute-force.kql
        ├── 02-privilege-escalation.kql
        └── 03-kerberoasting.kql
```

## Décisions d'architecture

- AD source de vérité (*AD-mastered*) plutôt qu'Okta-mastered
- Délégation d'authentification plutôt que synchronisation des mots de passe
- Autorisation centralisée à l'IdP (affectation d'app) plutôt que re-vérifiée dans chaque app
- Agent Okta sur un serveur membre plutôt que sur le DC (écart assumé en lab)
- AD on-premises sous VMware plutôt que sur Azure (simulation réaliste du data center)
- Onboarding Azure Arc via *service principal* au rôle minimal plutôt qu'en interactif
