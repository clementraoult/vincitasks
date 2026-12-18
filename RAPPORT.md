# Rapport de TP – CI/CD M1

Nom(s) : Clément Raoult, Deen (@deen380), Landry Sossa (@landry-sossa)
Dépôt : https://github.com/clementraoult/vincitasks

## Jour 1 – Contrôle des changements et premier pipeline

### Règles de protection choisies et justification

Ruleset « Protection main », statut Active, cible : branche par défaut (`main`).

| Règle activée | Risque couvert |
|---|---|
| Restrict deletions | Suppression accidentelle ou malveillante de `main`. |
| Block force pushes | Réécriture de l'historique, donc perte de commits déjà relus. |
| Require a pull request before merging (1 approbation) | Code arrivant sur `main` sans avoir été vu par une deuxième personne. |
| Dismiss stale pull request approvals when new commits are pushed | Commit ajouté après la revue et fusionné sous couvert de l'ancienne approbation. |
| Require review from Code Owners | Modification d'un fichier sensible (`.github/workflows/`) sans l'accord de son responsable. |
| Require conversation resolution before merging | Remarque d'un relecteur ignorée au moment de la fusion. |
| Require status checks to pass, branche à jour exigée | Fusion d'un code qui ne passe pas le lint ou les tests. |
| Require signed commits | Commit attribué à un membre de l'équipe par quelqu'un d'autre (nom et email falsifiés). |
| Liste de contournement (bypass list) vide | Compte privilégié ou compromis qui passerait outre les règles. |

### Preuve du refus de push direct

![Push direct sur main refusé (erreur GH013)](docs/push-direct-refuse.jpeg)

Le `git push` vers `main` est rejeté : `GH013: Repository rule violations`, « Changes must be made through a pull request ».

### Première exécution du pipeline (étape 8)

Exécution n°3 du workflow `CI`, à l'ouverture de la PR n°4, au vert.

| Mesure | Durée |
|---|---|
| Durée totale du job | 8 s |
| Étape `pip install` | 3 s |

### Test cassé volontairement (étape 9)

`test_health` modifié pour attendre `"status" == "ko"`.

![Exécutions du workflow : n°3 au vert, n°4 et n°5 en échec](docs/pipeline-test-casse.jpeg)

- Pipeline déclenché à 14 h 34 min 07, en échec à 14 h 34 min 22 : environ 15 secondes après le push.
- Ligne des logs qui donne la cause :

  ```
  E       AssertionError: assert 'ok' == 'ko'
  FAILED tests/test_tasks.py::test_health - AssertionError: assert 'ok' == 'ko'
  ```

- Retour au vert après `git revert` (exécution n°6).

Pourquoi cette durée compte : l'auteur est prévenu pendant qu'il travaille encore sur le changement et corrige aussitôt, avant la revue et avant `main`.

### Workflow en deux jobs avec matrice (étape 10)

![Graphe du workflow : Lint (ruff), puis la matrice de tests, 2 artefacts](docs/workflow-graphe.png)

- Job `Lint (ruff)`, puis job de tests qui en dépend (`needs: lint`).
- Tests exécutés en matrice sur Python 3.11 et 3.12.
- Permissions limitées à `contents: read`.
- Rapport JUnit archivé par `actions/upload-artifact@v4` avec `if: always()` : 2 artefacts par exécution, un par version de Python.

![Étapes du job Tests (Python 3.11)](docs/workflow-etapes-test.png)

### Durée de `pip install` avant / après cache (étape 11)

Cache pip de `actions/setup-python` activé (`cache: pip`).

| Job | Sans cache | Premier passage | Second passage |
|---|---|---|---|
| `lint` | 6 s | 3 s | 2 s |
| `test (3.11)` | 4 s | 4 s | 3 s |
| `test (3.12)` | 4 s | 4 s | 3 s |

- Sans cache : exécution sur `main` après la fusion de la PR n°6.
- Premier passage (PR n°7) : « pip cache is not found », cache de 15 Mo enregistré en fin de job.
- Second passage (relance) : « Cache restored successfully » dans les trois jobs.

Gain d'environ une seconde par job.

### Checks obligatoires et blocage d'une PR en échec (étape 12)

Trois checks exigés, et « Require branches to be up to date before merging » activé :

![Ruleset : checks obligatoires](docs/ruleset-checks-obligatoires.jpeg)

PR n°9 (`test/pr-en-echec`), avec `test_health` cassé :

![PR n°9 approuvée, checks en échec, bouton Merge grisé](docs/pr-en-echec-bloquee.jpeg)

La PR est approuvée, mais `Tests (Python 3.11)` échoue et `Tests (Python 3.12)` est annulé (`fail-fast` de la matrice) : le bouton « Merge pull request » est grisé. PR fermée sans fusion.

### Badge et annulation des exécutions obsolètes (étape 13)

- Badge `CI` ajouté en haut du `README.md`.

  ![Badge CI « passing » en haut du README](docs/badge-ci.png)

- Bloc `concurrency` (`group: ci-${{ github.ref }}`, `cancel-in-progress: true`) : un nouveau commit sur une branche annule l'exécution encore en cours sur cette branche.

### Bonus : équivalent GitLab CI

Fichier `.gitlab-ci.yml` exécuté sur https://gitlab.com/clement.raoult92700-group/vincitasks : pipeline n°3206846782 au vert, 3 jobs, 18 tests remontés dans le rapport JUnit (9 par version de Python).

![Pipeline GitLab au vert : stage lint puis stage test, 18 tests](docs/pipeline-gitlab.png)

| Élément | GitHub Actions | GitLab CI |
|---|---|---|
| Fichier | `.github/workflows/ci.yml` | `.gitlab-ci.yml` à la racine |
| Déclenchement | `on: push / pull_request` | `workflow: rules` |
| Environnement | `runs-on: ubuntu-latest` + `actions/setup-python` | `image: python:3.12` (conteneur Docker) |
| Récupération du code | étape `actions/checkout` | automatique |
| Ordre des jobs | `needs: lint` | `stages` et `needs: [lint]` |
| Matrice | `strategy: matrix` | `parallel: matrix` |
| Cache pip | `cache: pip` dans `setup-python` | bloc `cache` (`key: files`, `paths`) |
| Rapport JUnit | `actions/upload-artifact` + `if: always()` | `artifacts: when: always` + `reports: junit` |
| Annulation des exécutions obsolètes | `concurrency` | `interruptible` + `workflow: auto_cancel` |

### Bonus : hook pre-commit

`.pre-commit-config.yaml` lance `ruff` (version 0.7.4, celle du projet) avant chaque commit. Activation par `pip install pre-commit` puis `pre-commit install`. Vérifié avec `pre-commit run --all-files` : `ruff ... Passed`.

### Bonus : commits signés

Signature des commits par clé SSH, configurée dans le dépôt :

```bash
git config gpg.format ssh
git config user.signingkey ~/.ssh/id_ed25519_perso.pub
git config commit.gpgsign true
```

La même clé publique est déclarée sur GitHub avec le type « Signing Key ».

Règle « Require signed commits » activée dans le ruleset « Protection main » :

![Ruleset : Require signed commits](docs/ruleset-commits-signes.png)

![Commits marqués « Verified » sur main](docs/commits-verified.png)

Les commits signés (`7bc1580`) et les commits de fusion créés par GitHub portent la mention « Verified ».

### Difficultés rencontrées

- Indentation YAML perdue en copiant `ci.yml` depuis le sujet : les deux premières exécutions ont échoué en 0 s.
- `git revert HEAD` lancé deux fois : le second a annulé le premier, il a fallu un troisième revert.
- PR sur le pipeline impossible à approuver : `CODEOWNERS` ne désignait que l'auteur comme propriétaire de `.github/workflows/`. Corrigé par la PR n°5.
- Commit fait par erreur sur le `main` local, retrouvé dans la branche de fonctionnalité. Corrigé par un rebase.

## Jour 2 – Build, versionnement et déploiement continu

### Image Docker (TP 2A, étapes 1 et 2)

`Dockerfile` multi-stage sur `python:3.12-slim`, utilisateur non root (UID 10001), gunicorn sur le port 8000, `HEALTHCHECK` sur `/health`.

Test en local de `vincitasks:local` (construite avec `APP_VERSION=0.0.1-local`) :

| Vérification | Résultat |
|---|---|
| `curl /health` | `{"status":"ok","version":"0.0.1-local"}` |
| `docker exec vt id` | `uid=10001(vincitasks) gid=10001(vincitasks)` |
| État du `HEALTHCHECK` | `healthy` |

Taille des images (`docker images`) :

| Image de base | Taille |
|---|---|
| `python:3.12-slim` | 196 Mo |
| `python:3.12` | 1,64 Go |

L'image complète est environ 8 fois plus lourde.

### Publication de l'image (TP 2A, étapes 3 et 4)

Workflow `CD` (`.github/workflows/cd.yml`), job `image`, permissions `contents: read` et `packages: write`. Image publiée sur `ghcr.io/clementraoult/vincitasks`.

| Déclencheur | Tags publiés | Durée du job |
|---|---|---|
| Fusion de la PR n°14 dans `main` | `sha-40b0e88` | 42 s |
| Tag git `v1.0.0` | `1.0.0`, `latest`, `sha-40b0e88` | 34 s, couches reprises du cache (`CACHED`) |

Package public sur ghcr.io, avec les trois tags de l'image :

![Package vincitasks sur ghcr.io : tags latest, 1.0.0 et sha-40b0e88](docs/package-ghcr-tags.png)

Tag git `v1.0.0`, posé sur le commit `40b0e88` :

![Tag git v1.0.0 sur GitHub](docs/tag-git-v1.0.0.png)

Digest de l'image `1.0.0` :

```
sha256:e789d79db3a746dc9fa6e7e4edc109b4b80053a8ac7b73a5fa446d22ed185aca
```

Différence entre un tag et un digest : un tag est un nom lisible que l'on peut déplacer d'une image à une autre, alors qu'un digest est l'empreinte du contenu de l'image et ne peut désigner que celle-là.

### Environnements de déploiement (TP 2B, étape 5)

| Environnement | Règles de protection | Branches et tags autorisés |
|---|---|---|
| `recette` | aucune | `main`, `v*` |
| `production` | Required reviewers (`deen380`, `landry-sossa`), Prevent self-review activé | `main`, `v*` |

![Configuration de l'environnement production](docs/environnement-production.png)

### Jobs de déploiement et processus complet (TP 2B, étapes 6 et 7)

Le workflow `cd.yml` enchaîne `image` → `deploy-recette` → `deploy-production`. Les deux déploiements utilisent l'image par digest, puis lancent le test de fumée.

Après la fusion de la PR n°16, la recette est déployée puis l'exécution attend l'approbation de la production :

![Déploiement production en attente d'approbation](docs/cd-attente-approbation.png)

Résumé de déploiement, après approbation par `landry-sossa` :

![Résumé du déploiement en production et approbation](docs/cd-resume-production.png)

### Release automatique (TP 2C, étape 8)

Le job `release` s'exécute après la production, uniquement sur un tag `v*`, avec la permission `contents: write`.

![Exécution du CD sur le tag v1.1.0](docs/cd-tag-v1.1.0.png)

![Release v1.1.0](docs/release-v1.1.0.png)

Pourquoi `v1.1.0` est un incrément mineur : le champ `priorite` est une fonctionnalité ajoutée de façon rétrocompatible. Il est facultatif (valeur par défaut `normale`), donc un client existant fonctionne comme avant. Rien n'est cassé (pas un majeur) et ce n'est pas une correction de bug (pas un correctif).

### Workflow de retour arrière (TP 2C, étape 9)

Le workflow `rollback.yml` se lance à la main (`workflow_dispatch`) avec l'entrée obligatoire `version`, dans l'environnement `production`. Il tire l'image `ghcr.io/clementraoult/vincitasks:<version>`, la déploie et lance le test de fumée.

![Retour arrière vers la version 1.0.0](docs/rollback-succes.jpeg)

Échec explicite si l'image n'existe pas (test avec `9.9.9`) :

![Échec explicite sur une version inexistante](docs/rollback-echec-version-inexistante.jpeg)

### Exercice d'incident (TP 2C, étape 10)

Scénario : la 1.1.0 est déclarée défectueuse, retour à la 1.0.0 avec le workflow Rollback, approuvé par `landry-sossa`.

- Heure de la décision : 15:02:11
- Heure du test de fumée réussi : 15:04:55
- Temps de restauration : **2 min 44 s**

![Étapes du job de retour arrière, test de fumée réussi](docs/incident-rollback-etapes.png)

Deux idées pour le réduire :

1. Raccourcir l'attente de l'approbation (2 min 29 s sur les 2 min 44 s), en prévenant le reviewer dès le lancement du Rollback.
2. Lancer le retour arrière automatiquement quand le test de fumée de la production échoue.

### Bonus : docker-compose

`docker-compose.yml` construit l'image et publie le port 8000. Lancement en une commande : `docker compose up -d --build`. Vérifié en local : `/health` répond `{"status":"ok","version":"local"}`.

### Bonus : manifeste Kubernetes

`k8s/vincitasks.yaml` contient un Deployment (2 réplicas, stratégie `RollingUpdate` avec `maxSurge: 1` et `maxUnavailable: 0`, `readinessProbe` HTTP sur `/health`) et un Service (port 80 vers 8000). Le manifeste n'a pas été appliqué sur un cluster.

### Bonus : release-please

`.github/workflows/release-please.yml` lance `googleapis/release-please-action` à chaque push sur `main`. L'action calcule la prochaine version à partir des commits conventionnels (`fix:` → correctif, `feat:` → mineur) et ouvre une PR de release ; la fusion de cette PR crée le tag et la release.

Résultat : depuis `v1.1.0`, `main` a reçu des commits `feat:`, l'action a donc calculé la version `1.2.0` (incrément mineur) et ouvert la PR n°21.

![PR de release 1.2.0 ouverte par release-please](docs/release-please-pr.png)

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

### Inventaire des secrets (TP 3A, étape 1)

`gitleaks detect -v` (version 8.16.0) : 46 commits analysés, 2 fuites, toutes deux dans le commit `6cbba09` (import du code de départ).

| Fichier et ligne | Règle gitleaks | Vrai secret ou faux positif ? | Justification |
|---|---|---|---|
| `app/config.py:9` | `aws-access-token` | Vrai secret | Identifiant de clé d'accès au format AWS (`AKIA…`), écrit en dur dans `STORAGE_ACCESS_KEY_ID`. |
| `app/config.py:10` | `generic-api-key` | Vrai secret | Clé secrète associée, écrite en dur dans `STORAGE_SECRET_ACCESS_KEY`. Le commentaire de la ligne 7 confirme que ces valeurs doivent sortir du code. |

`bandit -r app wsgi.py` (version 1.9.3) remonte deux alertes B105 :

| Fichier et ligne | Valeur signalée |
|---|---|
| `app/config.py:8` | `SECRET_KEY` |
| `app/config.py:10` | `STORAGE_SECRET_ACCESS_KEY` |

Les deux outils ne trouvent pas la même chose : seule la ligne 10 est commune.

- gitleaks reconnaît la **forme de la valeur** (préfixe `AKIA`, chaîne à forte entropie) et parcourt tout l'historique git. Il ne voit pas la ligne 8, dont la valeur est une phrase lisible.
- bandit analyse le **code Python** et se fie au **nom de la variable** (`secret`, `password`, `token`…). Il ne voit pas la ligne 9, dont le nom `STORAGE_ACCESS_KEY_ID` ne contient aucun de ces mots, et il ne regarde que les fichiers actuels.

### Procédure de remédiation (TP 3A, étape 2)

Procédure à appliquer si ces secrets étaient réels. Le dépôt est public : les secrets sont considérés comme compromis depuis le commit `6cbba09` du 15/12.

**Quoi faire en premier : révoquer.** Un secret publié reste exploitable tant qu'il est valide, quoi qu'on fasse dans le dépôt.

Ordre des actions :

1. Révoquer la clé de stockage (`STORAGE_ACCESS_KEY_ID` et `STORAGE_SECRET_ACCESS_KEY`) chez le fournisseur et en générer une nouvelle.
2. Remplacer `SECRET_KEY` par une nouvelle valeur. Les sessions signées avec l'ancienne deviennent invalides.
3. Fournir les nouvelles valeurs à l'application hors du code : variables d'environnement, secrets GitHub Actions.
4. Vérifier qu'aucun usage frauduleux n'a eu lieu (voir plus bas).
5. Retirer les valeurs du code et empêcher la récidive : gitleaks dans le pipeline et en hook pre-commit.
6. Décider de la réécriture de l'historique, puis rédiger un compte rendu de l'incident.

**Qui prévenir :**

- l'équipe et le responsable du projet, dès la découverte ;
- le responsable sécurité (RSSI) ;
- l'administrateur du compte de stockage, qui révoque la clé et fournit les journaux ;
- le délégué à la protection des données si des données personnelles ont pu être consultées (notification à la CNIL sous 72 heures).

**Comment vérifier qu'aucun usage frauduleux n'a eu lieu :**

- journaux d'accès du fournisseur de stockage, filtrés sur l'identifiant de la clé, depuis la date du commit : adresses IP, régions et opérations inhabituelles ;
- facturation et ressources créées sur le compte ;
- journaux de l'application : sessions ou actions anormales, puisque `SECRET_KEY` permet de forger des sessions.

**Faut-il réécrire l'historique Git ?** Seulement en complément, jamais à la place de la révocation.

| | |
|---|---|
| Avantages | Le secret n'apparaît plus dans l'historique, ni dans les prochains clones. Les scanners ne le signalent plus. |
| Risques | Tous les identifiants de commit changent : force push sur `main` (interdit par le ruleset, à désactiver temporairement), clones et PR en cours à refaire, signatures et tags à recréer. |
| Ce que cela ne résout pas | Le secret a déjà pu être copié : clones, forks, caches, robots qui scannent les dépôts publics. Les anciens commits restent accessibles par leur identifiant sur GitHub tant que le support ne les a pas purgés. |

Décision ici : révocation et rotation suffisent, l'historique n'est pas réécrit. Une fois la clé révoquée, la valeur présente dans l'historique ne donne plus aucun accès.

### Externalisation des secrets (TP 3A, étape 3)

- `app/config.py` : les trois valeurs en dur sont remplacées par `os.environ.get("NOM", "")`.
- Secret d'environnement `SECRET_KEY` ajouté à l'environnement `production`.

  ![Secret SECRET_KEY de l'environnement production](docs/secret-environnement-production.png)

- `scripts/deploy.sh` passe la variable au conteneur (`-e SECRET_KEY`) ; le job `deploy-production` la fournit via `env:`.
- Les tests passent toujours : `9 passed`.

### gitleaks en CI et en pre-commit (TP 3A, étape 4)

Workflow `.github/workflows/security.yml`, job `Secrets (gitleaks)`.

**Le job échoue-t-il alors que les secrets sont retirés ?** Sur l'historique complet, oui : gitleaks analyse chaque commit, et les valeurs sont toujours dans le commit `6cbba09`, même si elles ont disparu des fichiers actuels.

| Analyse | Commits analysés | Résultat |
|---|---|---|
| `gitleaks detect` en local, tout l'historique | 48 | 2 fuites |
| Job sur la PR n°23 | 2 | aucune fuite |

Sur une PR, `gitleaks-action` n'analyse que les commits de la PR : le job y est donc passé au vert, les deux commits de la PR ne contenant aucun secret.

`.gitleaksignore` liste les empreintes (`Fingerprint`) des deux secrets révoqués, avec la date de révocation en commentaire. Après ajout, l'analyse de tout l'historique ne remonte plus aucune fuite.

Hook pre-commit : `gitleaks` ajouté à `.pre-commit-config.yaml`, puis `pre-commit install`. Tentative de commit d'un faux jeton `ghp_` suivi de 36 caractères : commit refusé, règle `github-pat`.

![Commit d'un faux jeton refusé par le hook gitleaks](docs/pre-commit-gitleaks-refus.png)

Secret Protection et Push protection sont activés sur le dépôt.

![Secret Protection et Push protection activés](docs/secret-protection.png)

### Durcissement des workflows (TP 3A, étape 5)

Appliqué aux cinq workflows (`ci`, `cd`, `rollback`, `security`, `release-please`) :

- `permissions: {}` au niveau du workflow, puis les droits job par job :

  | Workflow | Job | Permissions |
  |---|---|---|
  | `ci.yml` | `lint`, `test` | `contents: read` |
  | `cd.yml` | `image` | `contents: read`, `packages: write` |
  | `cd.yml` | `deploy-recette`, `deploy-production` | `contents: read`, `packages: read` |
  | `cd.yml` | `release` | `contents: write` |
  | `rollback.yml` | `rollback` | `contents: read`, `packages: read` |
  | `security.yml` | `secrets` | `contents: read` |
  | `release-please.yml` | `release-please` | `contents: write`, `pull-requests: write` |

- `persist-credentials: false` sur tous les `actions/checkout` : aucun job ne pousse avec git.
- Actions épinglées par SHA de commit complet, version en commentaire :
  - `actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0`
  - `actions/setup-python@a26af69be951a213d495a4c3e4e4022e16d87065 # v5.6.0`
  - dans `security.yml` : `aquasecurity/trivy-action` (v0.36.0), puis `github/codeql-action/upload-sarif` (v3.39.7) et `actions/upload-artifact` (v4.6.2) après leur signalement par Semgrep
- Aucune commande `run:` n'utilise `${{ github.event... }}`.

### Dependabot (TP 3A, étape 6)

`.github/dependabot.yml` : écosystèmes `pip`, `github-actions` et `docker`, fréquence hebdomadaire.

Après la fusion, Dependabot a ouvert 11 PR (n°25 à 35), non fusionnées :

| Écosystème | PR | Mises à jour proposées |
|---|---|---|
| `pip` | 5 | flask 3.0.3 → 3.1.3, werkzeug 3.0.3 → 3.1.9, jinja2 3.1.4 → 3.1.6, pytest 8.3.3 → 9.2.0, ruff 0.7.4 → 0.17.7 |
| `github-actions` | 5 | actions/checkout 4.4.0 → 7.0.1, actions/setup-python 5.6.0 → 7.1.0, docker/login-action 3 → 4, docker/metadata-action 5 → 6, gitleaks/gitleaks-action 2 → 3 |
| `docker` | 1 | python 3.12-slim → 3.15-slim |

![PR ouvertes par Dependabot](docs/dependabot-pr.png)

Dix PR ont leurs checks au vert. La PR n°31 (flask 3.1.3) échoue à l'installation : flask 3.1.3 est incompatible avec `Werkzeug==3.0.3`, encore fixé dans `requirements.txt`. Les deux mises à jour doivent être faites ensemble.

### Pipeline de sécurité (TP 3B, étape 7)

`security.yml` : déclencheurs `push` sur `main`, `pull_request`, `schedule` hebdomadaire et `workflow_dispatch`. Jobs en parallèle. Première exécution, sur la PR n°36 :

| Job | Outil | Bloquant | Résultat |
|---|---|---|---|
| `secrets` | gitleaks | oui | succès |
| `sast` | Semgrep | non | succès, rapport SARIF envoyé |
| `bandit` | Bandit | oui | échec : 3 alertes Medium (B104, B608, B506) |
| `sca` | pip-audit et Trivy | oui | échec : 25 vulnérabilités dans 4 paquets |
| `image` | Trivy et SBOM | oui | échec : 11 vulnérabilités HIGH dans l'image |

### Contrôles obligatoires (TP 3B, étape 8)

`Secrets (gitleaks)`, `SAST (Bandit)`, `SCA (pip-audit et Trivy)` et `Image (Trivy et SBOM)` ajoutés aux status checks requis de `main`. Sur le code actuel, le workflow échoue (exécution n°50029123271).

![Ruleset : sept checks requis](docs/ruleset-checks-securite.png)

![PR n°36 bloquée par les trois checks de sécurité en échec](docs/pr-bloquee-checks-securite.png)

Problèmes détectés :

| Outil | Règle ou CVE | Fichier ou paquet | Sévérité |
|---|---|---|---|
| Bandit | B104, écoute sur toutes les interfaces | `wsgi.py:6` | Medium |
| Bandit | B608, injection SQL | `app/routes.py:72` | Medium |
| Bandit | B506, `yaml.load` non sûr | `app/routes.py:80` | Medium |
| pip-audit | PYSEC-2026-2151 | flask 3.0.3 | non fournie |
| pip-audit | PYSEC-2026-1860, 2044, 2045, 2046, 2320, 3417, 4312 | werkzeug 3.0.3 | non fournie |
| pip-audit | PYSEC-2026-1471, 1472, 1475 | jinja2 3.1.4 | non fournie |
| pip-audit | PYSEC-2026-1872, 1873, 2275 | requests 2.31.0 | non fournie |
| Trivy (image) | CVE-2026-136270 | glibc (`libc-bin`, `libc6`) | HIGH |
| Trivy (image) | CVE-2026-107494, CVE-2026-124709 | OpenSSL (`libssl3t64`, `openssl`, `openssl-provider-legacy`) | HIGH |
| Trivy (image) | CVE-2026-124851 | `libzstd1` | HIGH |
| Trivy (image) | CVE-2026-150246 | `login.defs`, `passwd` | HIGH |
| Semgrep | `tainted-sql-string` | `app/routes.py:72` | error |
| Semgrep | `avoid-pyyaml-load` | `app/routes.py:80` | error |
| Semgrep | `avoid_app_run_with_bad_host` | `wsgi.py:6` | warning |

pip-audit compte 25 vulnérabilités dans 4 paquets, soit 14 identifiants distincts ; il ne donne pas de sévérité. Trivy compte 11 vulnérabilités HIGH, soit 5 CVE distinctes, toutes dans les paquets Debian de l'image de base.

Onglet Security › Code scanning : 20 alertes Semgrep. Les trois du tableau concernent le code de l'application ; les autres portent sur les workflows (actions référencées par tag), `dependabot.yml` et le manifeste Kubernetes.

### Correction du code (TP 3C, étape 9)

Branche `fix/securite`. Tests de non-régression écrits d'abord dans `tests/test_security.py`, constatés en échec, puis code corrigé.

| Faille | Test de non-régression | Correction | Avant | Après |
|---|---|---|---|---|
| Injection SQL dans la recherche (`app/routes.py`) | `?q=' OR '1'='1` ne renvoie aucune tâche | requête paramétrée (`LIKE ?`) | échec : 2 tâches renvoyées | succès |
| `yaml.load` dans l'import (`app/routes.py`) | un document `!!python/object/apply:os.system` est refusé (400) | `yaml.safe_load`, 400 si le YAML est invalide ou n'est pas une liste | échec : 201 | succès |
| Serveur de développement (`wsgi.py`) | ni `debug=True` ni `0.0.0.0` dans `wsgi.py` | `app.run(host="127.0.0.1", port=8000)` | échec | succès |

Avant correction : `3 failed`. Après correction : `12 passed` (9 tests existants et 3 nouveaux). `bandit -r app wsgi.py --severity-level medium` : `No issues identified`.

### Mise à jour des dépendances (TP 3C, étape 10)

Versions choisies d'après les correctifs indiqués par pip-audit et les PR Dependabot :

| Paquet | Avant | Après |
|---|---|---|
| Flask | 3.0.3 | 3.1.3 |
| Werkzeug | 3.0.3 | 3.1.9 |
| Jinja2 | 3.1.4 | 3.1.6 |
| requests | 2.31.0 | 2.33.0 |

`gunicorn` et `PyYAML` n'avaient aucune vulnérabilité connue, ils ne changent pas. Les tests passent (`12 passed`) et `pip-audit -r requirements.txt` répond `No known vulnerabilities found`.

### Exception documentée (TP 3C, étape 11)

Aucune vulnérabilité ne reste sans correctif applicable : les 11 vulnérabilités HIGH de l'image venaient de paquets Debian déjà corrigés en amont, appliqués par `apt-get upgrade` dans le `Dockerfile`.

`.trivyignore` contient donc une exception fictive, en commentaire, pour montrer le format :

```
# Identifiant   : CVE-2026-00000
# Justification : bibliothèque présente dans l'image de base mais jamais
#                 appelée par l'application ; aucun correctif publié.
# Validé par    : Deen (@deen380)
# Expiration    : 2027-01-16 (30 jours maximum, règle R8)
# CVE-2026-00000 exp:2027-01-16
```

### Matrice de conformité PSSI (TP 3C, étape 12)

| Règle | Contrôle automatisé | Où dans le pipeline | Preuve produite | Limite ou risque résiduel |
|---|---|---|---|---|
| R1 | gitleaks sur l'historique complet, hook pre-commit, Push protection | `security.yml`, job `secrets` (check requis) ; poste du développeur ; GitHub | Résultat du check sur chaque PR, journal du job | Les deux secrets d'origine restent dans l'historique (révoqués, listés dans `.gitleaksignore`). Le délai de révocation de 24 heures n'est pas mesuré par le pipeline. Sur une PR, l'action n'analyse que les commits de la PR. |
| R2 | PR obligatoire avec 1 approbation et revue d'un code owner ; approbation de l'environnement `production` avec Prevent self-review | Ruleset « Protection main » ; job `deploy-production` de `cd.yml` | Historique des PR, approbation tracée dans l'exécution, résumé de déploiement | Deux relecteurs seulement. Le workflow Rollback passe par l'approbation de l'environnement, mais sans PR. |
| R3 | pip-audit, Trivy sur les fichiers et sur l'image (HIGH et CRITICAL) | `security.yml`, jobs `sca` et `image` (checks requis) | Résultat des checks, journaux des jobs | Une vulnérabilité publiée après la fusion n'est vue qu'à l'analyse hebdomadaire ou par Dependabot. |
| R4 | Bandit, bloquant à partir de la sévérité moyenne ; Semgrep et CodeQL en rapport | `security.yml`, jobs `bandit` (check requis), `sast` et `codeql` | Résultat du check, alertes dans Security › Code scanning (SARIF) | Semgrep et CodeQL ne sont pas bloquants. Chaque outil a manqué au moins une faille vue par un autre. |
| R5 | Analyse Trivy de l'image ; `Dockerfile` sur `python:3.12-slim` avec un utilisateur non root (UID 10001) | `security.yml`, job `image` (check requis) | Journal du job | L'image analysée est construite dans `security.yml`, ce n'est pas celle publiée par `cd.yml`. L'exécution sans root n'est vérifiée par aucun contrôle automatique. |
| R6 | SBOM au format CycloneDX | `security.yml`, job `image` | Artefact `sbom.cdx.json`, conservé 90 jours | Le SBOM est produit à chaque exécution du workflow de sécurité, il n'est pas attaché à la release ni à l'image publiée. |
| R7 | `permissions: {}` puis droits job par job, `persist-credentials: false`, secret d'environnement `SECRET_KEY` | Les cinq workflows ; environnement `production` | Fichiers des workflows versionnés | Aucun contrôle bloquant ne vérifie les permissions d'un nouveau workflow. Les secrets GitHub ne sont pas un coffre dédié avec rotation. |
| R8 | Format d'exception dans `.trivyignore` : identifiant, justification, validé par, expiration | Fichier versionné, modifié par PR | Historique git et revue de la PR | La durée de 30 jours et la validation par le RSSI ne sont pas vérifiées automatiquement. |
| R9 | **Non couverte** | | | Proposition : analyse dynamique (OWASP ZAP baseline) de la recette après `deploy-recette`, bloquante avant la production. |
| R10 | Rétention de 90 jours fixée sur l'artefact SBOM | `security.yml`, job `image` | Artefact et journaux des exécutions | Couverte en partie : la rétention des journaux dépend du réglage du dépôt, elle n'est pas fixée par le pipeline. L'artefact JUnit de la CI n'a pas de rétention explicite. |

### Bonus : CodeQL comparé à Semgrep

Job `SAST (CodeQL)` ajouté à `security.yml` (`init@v3` et `analyze@v3`, `queries: security-extended`). Pour comparer les deux outils, le workflow a été lancé sur la branche `test/codeql-comparaison`, qui contient l'ancien code vulnérable.

| Faille | CodeQL | Semgrep |
|---|---|---|
| Injection SQL (`app/routes.py`) | `py/sql-injection`, high | `tainted-sql-string`, error |
| `yaml.load` (`app/routes.py:80`) | `py/unsafe-deserialization`, critical | `avoid-pyyaml-load`, error |
| `debug=True` (`wsgi.py:6`) | `py/flask-debug`, high | règle personnalisée uniquement (voir plus bas) |
| Écoute sur `0.0.0.0` (`wsgi.py:6`) | non détecté | `avoid_app_run_with_bad_host`, warning |

Les deux outils trouvent les deux failles principales. CodeQL donne une sévérité de sécurité (high, critical) et détecte `debug=True` sans règle supplémentaire. Semgrep signale l'écoute sur toutes les interfaces et analyse aussi les workflows et les fichiers YAML. Sur le code corrigé, aucun des deux ne remonte d'alerte dans le code de l'application.

### Bonus : règle Semgrep personnalisée

`.semgrep/no-debug-true.yml`, règle `vincitasks-no-debug-true` : le motif `$APP.run(..., debug=True, ...)` est signalé en `ERROR`. Le job `sast` la charge avec `--config .semgrep/`. Sur l'ancien code, elle signale bien `wsgi.py:6`.

### Bonus : signature de l'image avec cosign

Dans `cd.yml`, le job `image` signe l'image par digest avec `cosign sign --yes` en mode sans clé (permission `id-token: write`). Les jobs `deploy-recette` et `deploy-production` lancent `cosign verify` avant le déploiement, en exigeant que la signature vienne du workflow `cd.yml` de ce dépôt.

## Jour 4 – DAST, non-régression, performance du pipeline

Dépôt de référence : https://github.com/clementraoult/vincitasks (branche `main`). Tout le travail du jour 4 y est fait, par PR.

### DAST avec OWASP ZAP (étape 1)

Branche `tp4`, PR #40. Le DAST (analyse dynamique) teste l'application en fonctionnement, par des requêtes HTTP, là où les outils du jour 3 lisaient le code sans l'exécuter. C'est le contrôle demandé par la règle R9 de la PSSI, notée « non couverte » dans la matrice du jour 3.

**Fichier de règles.** `zap-rules.tsv`, copié depuis les ressources à la racine du dépôt. Une ligne par règle : identifiant, tabulation, action, tabulation, commentaire. Les séparateurs sont de vraies tabulations (vérifié avec `cat -A`, qui les affiche `^I`).

| Identifiant | Action de départ | Alerte |
|---|---|---|
| 10021 | FAIL | X-Content-Type-Options Header Missing |
| 10038 | WARN | Content Security Policy (CSP) Header Not Set |
| 10049 | IGNORE | Non-Storable Content |

`FAIL` fait échouer le scan, `WARN` signale sans bloquer, `IGNORE` masque l'alerte.

**Workflow.** `.github/workflows/dast.yml`, un seul job `DAST (OWASP ZAP)` :

| Demande de l'énoncé | Réalisation |
|---|---|
| Déclenché après le CD | `on.workflow_run` avec `workflows: [CD]` et `types: [completed]` |
| Déclenché manuellement | `on.workflow_dispatch` |
| Seulement si le CD a réussi | `if: github.event_name == 'workflow_dispatch' \|\| github.event.workflow_run.conclusion == 'success'` |
| Code analysé | `actions/checkout` sur `github.event.workflow_run.head_sha`, le commit que le CD vient de déployer (ou la branche choisie en lancement manuel) |
| Recette simulée, comme au jour 2 | `docker build -t vincitasks:dast --build-arg APP_VERSION=dast .`, puis `scripts/deploy.sh recette vincitasks:dast` et `scripts/smoke-test.sh dast`, qui attend que `/health` réponde avec la bonne version |
| Tâche de test | `curl` en `POST` sur `/tasks`, pour que la page analysée ne soit pas vide |
| Scan baseline | commande de l'énoncé : `zap-baseline.py -t http://localhost:8000/tasks -c zap-rules.tsv -r zap-rapport.html -J zap-rapport.json -I` |
| Archivage des rapports | `actions/upload-artifact@v4` avec `if: always()`, artefact `zap-rapport` |

Détail de la commande de scan :

| Élément | Rôle |
|---|---|
| `chmod a+w "$PWD"` | le conteneur ZAP tourne avec un autre utilisateur que le runner, il lui faut le droit d'écrire les rapports dans le dossier monté |
| `--network host` | le conteneur partage le réseau du runner, donc `localhost:8000` désigne bien l'application |
| `-v "$PWD:/zap/wrk:rw"` | monte le dépôt dans le conteneur : ZAP y lit `zap-rules.tsv` et y écrit les rapports |
| `zap-baseline.py` | scan passif : ZAP parcourt l'application pendant une minute et analyse les réponses, sans lancer d'attaque |
| `-c zap-rules.tsv` | applique les décisions FAIL, WARN et IGNORE |
| `-r` et `-J` | rapports HTML et JSON |
| `-I` | une alerte en WARN ne fait pas échouer le scan, seule une alerte en FAIL le fait |

Le workflow suit le durcissement du jour 3 : `permissions: {}` au niveau du workflow, `contents: read` sur le job, `persist-credentials: false`, action `checkout` référencée par SHA.

Deux limites :

- GitHub ne prend en compte `workflow_run` et `workflow_dispatch` que pour un workflow présent sur la branche par défaut. Le premier scan n'est donc possible qu'après la fusion de la PR.
- Le CD ne se termine qu'après l'approbation de l'environnement `production`. Déclenché par `workflow_run`, le DAST passe donc après la mise en production, alors que R9 le demande avant. L'application analysée est par ailleurs reconstruite sur le runner, ce n'est pas l'image publiée par le CD.

**Premier scan.** Après la fusion de la PR #40, le workflow a été lancé à la main sur `main` ([exécution 50312557016](https://github.com/clementraoult/vincitasks/actions/runs/50312557016), 1 min 27 s). La construction, le démarrage, le test de santé et la création de la tâche passent ; l'étape du scan échoue, les deux rapports sont archivés dans l'artefact `zap-rapport`.

![Journal du premier scan : étape « Scan baseline OWASP ZAP » en échec, 1 FAIL, 3 WARN, 1 IGNORE, 63 PASS](docs/dast-premier-scan-echec.png)

![Rapport ZAP du premier scan : 1 alerte moyenne, 3 faibles, 1 information](docs/zap-rapport-avant.png)

ZAP (version 2.17.1) a visité 4 adresses : `/tasks` (200), `/`, `/robots.txt` et `/sitemap.xml` (404). 63 règles passent, 5 alertes sont levées, aucune de risque élevé. Le scan échoue à cause de la seule alerte en `FAIL` : avec l'option `-I`, les `WARN` ne changent pas le code de retour.

**Décision pour chaque alerte.**

| Règle | Alerte | Risque (ZAP) | Où | Décision | Justification |
|---|---|---|---|---|---|
| 10021 | X-Content-Type-Options Header Missing | faible | `/tasks` | FAIL | Sans `nosniff`, un navigateur peut interpréter une réponse autrement que selon son type déclaré. La correction tient en un en-tête, rien ne justifie de la tolérer. |
| 10038 | Content Security Policy (CSP) Header Not Set | moyen | `/`, `/robots.txt` | FAIL (était WARN) | C'est l'alerte la plus grave du scan. La PSSI rend bloquantes les anomalies de sévérité moyenne ou supérieure pour l'analyse du code (R4), la même exigence est appliquée ici à l'analyse dynamique. |
| 10063 | Permissions Policy Header Not Set | faible | pages 404 | WARN | L'application est une API JSON, elle n'utilise aucune fonction du navigateur (caméra, géolocalisation). L'alerte ne touche que les pages d'erreur. Elle reste visible dans le rapport. |
| 90004 | Cross-Origin-Resource-Policy Header Missing or Invalid | faible | `/tasks` | WARN | Protège contre la lecture de la réponse depuis un autre site. L'API n'a ni authentification ni cookie, l'exposition est limitée. À traiter avec l'ajout d'une authentification. |
| 10049 | Storable and Cacheable Content | information | les 4 adresses | IGNORE | Niveau information. La même règle signale aussi l'état voulu (« Non-Storable Content ») une fois `Cache-Control: no-store` en place, elle ne peut donc pas être bloquante. Le contrôle est porté par le test des en-têtes de l'étape 2. |

Les règles 10063 et 90004, absentes du fichier de départ, sont écrites dans `zap-rules.tsv` pour que la décision soit versionnée. Une règle absente du fichier est traitée en `WARN` par défaut.

Lien avec la PSSI : ce scan est le contrôle demandé par R9 (tests dynamiques de la recette). Le fichier `zap-rules.tsv` est versionné et modifié par PR, donc toute règle passée en `WARN` ou `IGNORE` est une dérogation relue et tracée (R2, R8). Les rapports archivés servent de preuve (R10).

**Déclenchement automatique.** Les premiers scans ont été lancés à la main, parce que les exécutions du CD restaient en attente d'approbation de la production. Une fois la production approuvée sur le CD de la PR #43, le CD s'est terminé à 15:29:27 UTC (13 min 40 s, attente comprise) et le DAST est parti seul à 15:29:29, par l'événement `workflow_run` ([exécution 50327013482](https://github.com/clementraoult/vincitasks/actions/runs/50327013482), succès en 1 min 29 s).

![CD de la PR #43 terminé après approbation de la production : image 36 s, recette 19 s, production 25 s](docs/cd-fusion-43-production.png)

![Liste des exécutions DAST : la n°5 est déclenchée par la fin du CD (« completed »), les quatre précédentes ont été lancées à la main](docs/dast-liste-declenchement-auto.png)

### Correction des en-têtes et test de non-régression (étape 2)

Le premier scan ZAP a identifié les en-têtes manquants `X-Content-Type-Options` et `Content-Security-Policy`. Une fonction `@app.after_request` ajoutée dans `app/__init__.py` applique les en-têtes suivants à toutes les réponses :

| En-tête | Valeur | Protection |
|---|---|---|
| `X-Content-Type-Options` | `nosniff` | Empêche le navigateur d'interpréter un fichier avec un type de contenu différent du type déclaré |
| `Content-Security-Policy` | `default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'; object-src 'none'` | Limite strictement les ressources, objets et cadres autorisés |
| `Cache-Control` | `no-store` | Évite le stockage de données applicatives sensibles dans les caches |
| `Permissions-Policy` | `camera=(), microphone=(), geolocation=()` | Désactive les API navigateur sensibles inutilisées |
| `Cross-Origin-Resource-Policy` | `same-origin` | Limite le chargement des ressources depuis un autre site |

`tests/test_en_tetes.py` vérifie les en-têtes sur `/health`, `/tasks` et `POST /tasks`. Le scan relancé sur la branche de correction (exécution n°2) se termine avec `FAIL-NEW: 0`, `WARN-NEW: 0`, `IGNORE: 1` et `PASS: 67`. Le résultat est identique sur l'exécution n°3, où la règle 10038 (CSP) est passée en `FAIL`.

![Exécution DAST n°3, après correction : toutes les étapes au vert, dont le scan baseline](docs/dast-scan-apres-correction.png)

![Résumé de la même exécution : artefact `zap-rapport` archivé (rapports HTML et JSON)](docs/dast-artefact-zap-rapport.png)

![`pytest tests/test_en_tetes.py -v` : 3 passed](docs/pytest-en-tetes.png)

Les règles ZAP ont été complétées :

| Identifiant | Action | Justification |
|---|---|---|
| 10055 | WARN | CSP renforcée, alerte résiduelle de cohérence sans perte fonctionnelle |
| 10063 | WARN | Permissions Policy ajoutée; l'API laisse peu de surface matérielle aux navigateurs |
| 90004 | WARN | `Cross-Origin-Resource-Policy: same-origin` ajouté pour limiter les accès croisés |

### IAST pédagogique (étape 3)

Le test `tests/test_iast.py` instrumente la connexion SQLite pendant les tests. Une sonde remplace `execute()`, inspecte le texte SQL et recherche le marqueur `ZZTAINTZZ`. Si une donnée utilisateur apparaît directement dans le SQL au lieu d'être passée en paramètre lié, la sonde enregistre une alerte.

Preuve sur l'ancien code : sur le commit vulnérable `a888cd9`, le test IAST a échoué avec `1 failed, 2 passed`. La sonde a détecté :

```text
SELECT * FROM tasks WHERE title LIKE '%ZZTAINTZZ%'
```

![Échec du test IAST sur le commit vulnérable `a888cd9` : 1 failed, 2 passed](docs/iast-echec-ancien-code.png)

Preuve sur le code corrigé : `pytest tests/test_iast.py` termine avec `3 passed`.

![Succès du test IAST sur `main` : 3 passed](docs/iast-succes-code-corrige.png)

Ce test ne détecte pas les injections dans des puits d'évaluation non surveillés, les failles XSS ou CSRF, les problèmes d'authentification, les vulnérabilités de dépendances, ni les erreurs de configuration. Il est limité aux données qui utilisent le chemin `execute()` instrumenté et aux marqueurs visibles dans le texte SQL.

Dans VinciTasks, deux des trois failles du jour 3 lui échappent : le `yaml.load` de l'import, car la donnée dangereuse est interprétée par la bibliothèque YAML et n'atteint jamais `execute()`, et le serveur de développement (`debug=True`, écoute sur `0.0.0.0`), qui est un défaut de configuration sans aucun flux de données.

### Performance du pipeline (étape 4)

**Durées avant.** Relevées sur les dernières exécutions sur `main` avant optimisation (fusion de la PR #42), et sur le dernier scan DAST.

| Workflow | Durée avant | Détail |
|---|---|---|
| CI | 51 s | lint 8 s, puis les deux jobs de tests |
| Sécurité | 60 s | six jobs en parallèle, le plus long est `Image (Trivy et SBOM)`, 54 s |
| CD | 77 s jusqu'à l'attente d'approbation | image 33 s, recette 20 s, puis attente de l'approbation de `production` |
| DAST | 94 s | dont environ une minute d'exploration par ZAP |

**Optimisations appliquées** (PR #43). Deux options de l'énoncé étaient déjà en place : le cache des couches Docker dans le CD (`cache-from` et `cache-to: type=gha`, jour 2) et `concurrency` sur la CI (jour 1).

| Optimisation | Où | Effet |
|---|---|---|
| `paths-ignore: ["**.md", "docs/**"]` | déclencheur `push` de `ci.yml`, `security.yml` et `cd.yml` | une fusion qui ne touche que la documentation ne relance plus le pipeline |
| `concurrency` avec `cancel-in-progress: true` | `security.yml` | un nouveau push sur la même branche annule l'analyse en cours, devenue inutile |
| `timeout-minutes` (5 à 15 minutes) | tous les jobs des six workflows | un job bloqué est arrêté au lieu de tourner jusqu'à la limite par défaut de 6 heures |

Le filtre `paths-ignore` est posé sur `push` et pas sur `pull_request`. Sur une PR, les checks sont obligatoires : si le workflow ne démarre pas, GitHub attend un résultat qui n'arrive jamais et la PR reste bloquée. Une PR de documentation passe donc toujours les contrôles, c'est sa fusion qui ne relance plus rien.

**Durées après.**

| Workflow | Durée avant | Optimisation | Durée après |
|---|---|---|---|
| CI | 51 s | `paths-ignore` sur `push`, `timeout-minutes` | 54 s sur une fusion de code (PR #43) ; non déclenché sur une fusion de documentation (PR #44) |
| Sécurité | 60 s | `paths-ignore` sur `push`, `concurrency`, `timeout-minutes` | 56 s sur une fusion de code ; non déclenché sur une fusion de documentation |
| CD | 77 s | `paths-ignore` sur `push`, `timeout-minutes` | 90 s sur une fusion de code ; non déclenché sur une fusion de documentation |
| DAST | 94 s | `timeout-minutes` | 95 s |

![Workflow Sécurité sur la fusion de la PR #43 (commit `4122ae0`) : six jobs, 56 s au total](docs/securite-apres-fusion-43.png)

Lecture des résultats :

- La durée d'une exécution isolée ne change pas, les écarts (3 à 13 s) sont ceux d'un runner à l'autre. `concurrency` et `timeout-minutes` n'accélèrent pas une exécution, ils évitent des exécutions inutiles ou bloquées.
- Le gain mesuré vient de `paths-ignore` : la fusion de la PR #44 (`RAPPORT.md` et captures) n'a déclenché ni CI, ni Sécurité, ni CD, là où toute fusion en lançait trois jusque-là (51 s, 60 s et 77 s pour la PR #42). Seul Release Please a tourné.
- Effet secondaire utile : une fusion de documentation ne crée plus d'exécution CD en attente d'approbation de la production.

![Fusion de la PR #44 (commit `641d865`) : exécution de Release Please, seul workflow déclenché par ce push](docs/fusion-44-release-please.png)

![Liste des exécutions du CD : la plus récente est celle de la PR #43, la fusion de la PR #44 n'en a créé aucune](docs/cd-liste-en-attente.png)

### Indicateurs DORA et SLO (étape 5)

`scripts/dora.py`, copié depuis les ressources, lancé le 18/12/2026 :

```text
$ python scripts/dora.py --jours 7
=== Indicateurs DORA sur 7 jours ===
Fréquence de déploiement : 5, soit 0.71 par jour
Délai de mise en production : médiane 4.1 min
Taux d'échec des changements : 60 % (3 rollback(s))
Temps de restauration (rollback) : médiane 2.9 min

=== Performance de la CI (122 exécutions) ===
Durée médiane : 0.6 min, p95 : 1.1 min
Taux de succès : 89 %
SLO 95 % des CI < 10 min : respecté
```

Hypothèses du script et critique :

| Indicateur | Hypothèse du script | Critique |
|---|---|---|
| Fréquence de déploiement | un déploiement = une exécution du CD terminée avec succès | Les 5 déploiements datent tous du 16/12. Les 14 exécutions du CD lancées depuis attendent l'approbation de `production` : elles ne sont ni réussies ni en échec, le script les ignore. Deux des cinq viennent de tags (`v1.0.0`, `v1.1.0`), et celui de `v1.0.0` redéploie un commit déjà livré depuis `main`. |
| Délai de mise en production | date du commit → fin du CD réussi | La date est celle du commit de fusion, pas celle du premier commit de la branche : le temps de développement et de relecture n'est pas compté. Le délai dépend surtout de la vitesse à laquelle quelqu'un approuve la production. |
| Taux d'échec des changements | (CD en échec + rollbacks) / CD terminés | Les 60 % viennent de 3 exécutions du workflow Rollback, toutes faites pour les exercices du jour 2, dont une lancée exprès avec une version inexistante. Aucun CD n'est en échec. Le script compte un rollback même quand il échoue, et ne sait pas distinguer un exercice d'un incident. |
| Temps de restauration | durée d'exécution du workflow Rollback | Il mesure le temps d'exécution du retour arrière (attente d'approbation comprise), pas le temps entre la détection de l'incident et le retour du service. |
| Performance de la CI | toutes les exécutions terminées | Sur 122 exécutions : 108 succès, 6 échecs, 1 annulée, 7 en `action_required` (PR de robots en attente d'autorisation, durée nulle). Ces 8 dernières font baisser le taux de succès et la médiane sans être de vrais résultats. Le SLO de 10 minutes est très large pour une CI d'une minute. |

La liste des exécutions du CD (capture de l'étape 4) le montre : parmi les exécutions récentes, une seule est terminée, en 13 min 40 s dont 80 s de jobs (production approuvée après le lancement du script). Toutes les autres sont en « Waiting », invisibles pour le script.

Ces hypothèses conviennent à un TP, pas à une équipe : sept jours et cinq déploiements ne donnent pas de statistique fiable. Pour une vraie équipe, il faudrait :

- compter un déploiement par succès du job `deploy-production`, et traiter à part les exécutions en attente d'approbation ;
- mesurer le délai depuis le premier commit de la PR ;
- relier un échec à un incident réel (alerte de supervision, ticket, correctif urgent) et non au seul lancement d'un workflow ;
- mesurer la restauration entre l'alerte et le retour à la normale ;
- exclure les exécutions des robots et les exercices, et observer sur plusieurs semaines ;
- fixer un SLO proche de la réalité, par exemple 95 % des CI en moins de 3 minutes.

### Analyse de cause d'un échec (étape 6)

Échec choisi : la PR #41 (étapes 2 et 3), approuvée et verte, que GitHub refusait de fusionner.

**1. Symptôme.** Le 18/12, sur la PR #41 : 2 approbations, 11 checks au vert, et le message « Merging is blocked – Commits must have verified signatures ». Aucun workflow n'est en échec, le refus vient de la protection de la branche `main`.

![PR #41 : approuvée, 11 checks au vert, fusion bloquée pour commit non signé](docs/pr41-commit-non-signe.png)

**2. Composant défaillant.** La configuration, et non le code : le commit `6fdf343` de la PR ne portait pas de signature (GitHub : `verified: false`, raison `unsigned`), alors que le ruleset de `main` exige des commits signés depuis le jour 1.

**3. Cinq pourquoi.**

1. Pourquoi la fusion est-elle refusée ? Le ruleset de `main` exige des commits signés et vérifiés, et le commit de la PR ne l'est pas.
2. Pourquoi ce commit n'est-il pas signé ? Il a été créé sur le poste d'un contributeur dont le Git n'est pas configuré pour signer.
3. Pourquoi ce poste n'est-il pas configuré ? La signature a été mise en place au jour 1 sur le poste du propriétaire du dépôt. Rien dans le dépôt n'explique à un nouveau contributeur qu'elle est obligatoire ni comment l'activer.
4. Pourquoi ne le découvre-t-on qu'au moment de fusionner ? GitHub n'évalue cette règle qu'à la fusion. Aucun check de la PR ne la vérifie : tout était vert, les relecteurs avaient approuvé.
5. Pourquoi aucun check ne la vérifie-t-il ? La signature a été traitée comme un réglage de la plateforme, pas comme un contrôle du pipeline. Jusque-là, les autres contributeurs n'avaient créé que des commits de fusion depuis l'interface de GitHub, que la plateforme signe elle-même : la règle n'avait jamais été éprouvée avec un commit créé sur un autre poste.

**Cause principale.** Une exigence (commits signés) appliquée seulement en bout de chaîne, sans documentation pour les contributeurs ni contrôle précoce dans le pipeline.

**4. Correction et contrôle ajouté.**

- Correction : le commit a été recréé avec une signature (`61137f8`, auteur d'origine conservé, contenu identique) et poussé avec `git push --force-with-lease`. Le push a fait tomber les deux approbations (règle « dismiss stale approvals »), il a fallu approuver de nouveau avant de fusionner.
- Contrôle ajouté : job `Commits signés` dans `ci.yml`, exécuté sur chaque PR. Il interroge l'API GitHub et échoue si un commit de la PR n'est pas vérifié, en donnant son identifiant et son auteur. Le problème est signalé dès le premier push, avant la relecture, au lieu d'apparaître après les approbations. La requête a été vérifiée sur l'ancien commit `6fdf343`, qu'elle signale bien comme non signé.

  ![PR #45 : job `Commits signés` au vert dans la CI](docs/pr45-commits-signes.png)

- Limite : ce job n'est pas ajouté aux checks obligatoires, c'est le ruleset qui continue de bloquer. Il ne remplace pas la configuration de la signature sur chaque poste.

### Mise à jour de la matrice PSSI

La règle R9, notée « non couverte » au jour 3, l'est maintenant :

| Règle | Contrôle automatisé | Où dans le pipeline | Preuve produite | Limite ou risque résiduel |
|---|---|---|---|---|
| R9 | Scan dynamique OWASP ZAP (baseline) d'une recette simulée, décisions FAIL, WARN et IGNORE versionnées dans `zap-rules.tsv` ; test de non-régression des en-têtes | `dast.yml`, après le CD (`workflow_run`) ou à la main ; `tests/test_en_tetes.py` dans la CI | Artefact `zap-rapport` (HTML et JSON), journal de l'exécution | Le scan est passif, il ne lance aucune attaque. Déclenché à la fin du CD, il passe après l'approbation de la production et non avant. L'application analysée est reconstruite sur le runner, ce n'est pas l'image publiée. |
