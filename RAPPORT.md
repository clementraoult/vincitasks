# Rapport de TP – CI/CD M1

Nom(s) : Clément Raoult
Dépôt : https://github.com/clementraoult/vincitasks

## Jour 1 – Contrôle des changements et premier pipeline
- Règles de protection choisies et justification :

  Ruleset « Protection main », statut Active, cible : branche par défaut (`main`).

  | Règle activée | Risque couvert |
  |---|---|
  | Restrict deletions | Empêche la suppression, accidentelle ou malveillante, de la branche qui sert de référence aux déploiements. |
  | Block force pushes | Empêche de réécrire l'historique de `main`, donc de faire disparaître des commits déjà relus ou d'effacer la trace d'un changement. |
  | Require a pull request before merging (1 approbation) | Aucun code n'arrive sur `main` sans avoir été vu par une deuxième personne, ce qui limite les erreurs et les ajouts non souhaités d'un auteur seul. |
  | Dismiss stale pull request approvals when new commits are pushed | Une approbation ne vaut que pour le code relu : un commit ajouté après la revue ne peut pas passer sous couvert de l'ancienne approbation. |
  | Require review from Code Owners | Les fichiers sensibles (par exemple `.github/workflows/`) ne peuvent pas être modifiés sans l'accord de leur responsable désigné dans `CODEOWNERS`. |
  | Require conversation resolution before merging | Une remarque du relecteur ne peut pas être ignorée : la fusion reste bloquée tant que chaque discussion n'est pas traitée. |
  | Liste de contournement (bypass list) vide | Personne, pas même l'administrateur du dépôt, ne peut passer outre les règles, ce qui évite qu'un compte privilégié ou compromis pousse directement sur `main`. |

- Preuve du refus de push direct (capture) :

  ![Push direct sur main refusé par le ruleset (erreur GH013)](docs/push-direct-refuse.jpeg)

  Le `git push` vers `main` est rejeté avec l'erreur `GH013: Repository rule violations` et le message « Changes must be made through a pull request ».

- Première exécution du pipeline (étape 8) :

  Exécution n°3 du workflow `CI`, déclenchée à l'ouverture de la PR n°4, terminée au vert.

  | Mesure | Durée |
  |---|---|
  | Durée totale du job `test` | 8 s (12 s affichées dans l'onglet Actions, attente du runner comprise) |
  | Étape `pip install -r requirements-dev.txt` | 3 s |

  L'installation des dépendances est l'étape la plus longue du job, les autres (`checkout`, `setup-python`, `ruff`, `pytest`) prennent chacune une seconde ou moins.

- Test cassé volontairement (étape 9) :

  `test_health` modifié pour attendre `"status" == "ko"`. Le pipeline s'est déclenché à 14 h 34 min 07 et la croix rouge est apparue sur la PR à 14 h 34 min 22, soit environ 15 secondes après le push.

  Ligne des logs qui indique la cause de l'échec (étape `pytest`) :

  ```
  E       AssertionError: assert 'ok' == 'ko'
  FAILED tests/test_tasks.py::test_health - AssertionError: assert 'ok' == 'ko'
  ```

  Après `git revert`, le pipeline est repassé au vert (exécution n°6).

  Pourquoi cette durée est importante pour l'équipe : un retour en quelques secondes arrive pendant que l'auteur a encore le changement en tête, il corrige donc tout de suite, sans devoir se replonger dans le sujet plus tard. L'erreur est arrêtée sur la branche, avant la revue et avant `main`, donc elle ne bloque pas les collègues et ne part pas en production. Un pipeline lent pousse au contraire à enchaîner sur autre chose ou à fusionner sans attendre le résultat, ce qui retarde la détection et rend la cause plus difficile à retrouver.

- Durée du pipeline avant / après cache :

  Avant cache : 8 s pour le job, dont 3 s de `pip install`. Après cache : à mesurer.

- Difficultés rencontrées :

  - Indentation YAML perdue en copiant `ci.yml` depuis le sujet : les deux premières exécutions ont échoué immédiatement (0 s), le fichier étant invalide. Corrigé en rétablissant deux espaces par niveau.
  - `git revert HEAD` lancé deux fois de suite : le second a annulé le premier (commit « Reapply ») et le test était de nouveau cassé. Un troisième revert a rétabli le vert.
  - Un commit fait par erreur sur le `main` local s'est retrouvé dans la branche de fonctionnalité, puis a fait diverger `main` local et distant. Corrigé par un rebase de la branche et un réalignement de `main` sur `origin/main`.

## Jour 2 – Build, versionnement et déploiement continu

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
