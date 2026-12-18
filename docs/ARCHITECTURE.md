# Architecture du pipeline IaC

## 1. Objectif

Pipeline automatisé qui provisionne une infrastructure AWS (Terraform), la configure (Ansible), y déploie une application Docker, la teste, puis détruit toutes les ressources.

## 2. Vue d'ensemble

```
Développeur ──► GitHub (workflow_dispatch : environnement + action)
                    │
                    ▼
           GitHub Actions ──OIDC──► AWS STS (rôle IAM temporaire)
                    │
   validate → plan → approval ⏸ → apply → configure → test → destroy
                    │
   ┌────────────────┼──────────────────────┐
   ▼                ▼                      ▼
Terraform        Ansible                Smoke test
(VPC, SG,        (common, docker,       (curl /health)
 EC2, S3 state)   app)
```

## 3. Composants

| Composant | Rôle |
|---|---|
| Terraform (modules `network`, `compute`) | VPC, subnet, internet gateway, route table, security group, EC2 Ubuntu 24.04 |
| Backend S3 (`use_lockfile`) | State partagé, versionné, chiffré, verrouillé |
| Terraform `bootstrap` | Bucket S3, fournisseur OIDC GitHub, rôle IAM (exécuté une fois en local) |
| Ansible (rôles `common`, `docker`, `app`) | Mise à jour système, installation Docker, build et lancement de l'app |
| Docker | Exécution de l'application Flask (port 8080) |
| GitHub Actions | Orchestration multi-jobs avec dépendances |

## 4. Jobs du workflow

| Job | Dépend de | Rôle |
|---|---|---|
| validate | - | `terraform fmt`/`validate`, syntax-check Ansible |
| plan | validate | Aperçu des changements Terraform |
| approval | plan | Validation manuelle (environnement `approval`) |
| apply | approval | Création de l'infra (environnement `dev` ou `staging`) |
| configure | apply | Ansible : Docker + déploiement de l'app |
| test | apply, configure | `curl` sur `/health` |
| destroy | validate, apply, configure, test | Suppression des ressources (`if: always()`) |

## 5. Gestion des secrets

- **GitHub OIDC** : le pipeline obtient un rôle IAM temporaire, aucune clé AWS longue durée n'est stockée.
- Le rôle n'est utilisable que par ce dépôt (condition `sub`).
- **Clé SSH éphémère** générée à chaque exécution, transmise via un artifact d'1 jour.
- `AWS_ROLE_ARN` est stocké en variable GitHub (non sensible).

## 6. Workflow dispatch et environnements protégés

- Inputs : `environment` (dev / staging) et `action` (apply / destroy-only).
- Les environnements `approval` et `staging` exigent des reviewers.
- `destroy-only` permet de nettoyer à la demande.

## 7. Destruction automatique

Le job `destroy` s'exécute même si un job précédent échoue (`if: always()`), ce qui évite les ressources orphelines.

## 8. Incident rencontré et résolution

Le premier run a échoué avec `Not authorized to perform sts:AssumeRoleWithWebIdentity`. Le jeton OIDC de GitHub contenait un `sub` au format avec identifiants numériques (`repo:<owner>@<id>/<repo>@<id>:ref:...`). La condition du rôle IAM a été étendue pour accepter ce format en plus de l'ancien.

## 9. Preuves d'exécution

| Scénario | Résultat |
|---|---|
| `dev` + `apply` (avec approbation) | Succès, 7 jobs verts |
| `staging` + `apply` (approbations multiples) | Succès, 7 jobs verts |
| `dev` + `destroy-only` | Succès, `validate` + `destroy` uniquement |

## 10. Limites et améliorations

- Rôle IAM en `AdministratorAccess` : à restreindre (moindre privilège).
- Clé privée transitant par un artifact : en production, utiliser SSM Session Manager ou Vault.
- `dev` et `staging` partagent le même state : prévoir une clé de state par environnement.
- SSH ouvert à `0.0.0.0/0` : à limiter à une plage d'IP.
- Vault non utilisé : OIDC suffit pour AWS, Vault serait une évolution.