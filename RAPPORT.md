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

- Durée du pipeline avant / après cache :
- Difficultés rencontrées :

## Jour 2 – Build, versionnement et déploiement continu

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
