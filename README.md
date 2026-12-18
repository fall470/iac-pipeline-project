# Pipeline IaC : GitHub Actions + Terraform + Ansible

Pipeline CI/CD qui provisionne automatiquement une infrastructure AWS avec
**Terraform**, la configure avec **Ansible**, y déploie une application
**Docker**, la teste, puis **détruit toutes les ressources**. Aucun secret AWS
longue durée n'est stocké : l'authentification passe par **GitHub OIDC**.

## Fonctionnalités

- Provisionnement d'une VM AWS (VPC, subnet, security group, EC2 Ubuntu 24.04) via Terraform
- Configuration des serveurs via Ansible (rôles modulaires `common`, `docker`, `app`)
- Déploiement d'une application Flask dans un conteneur Docker
- Destruction automatique des ressources après les tests
- Authentification AWS sans clé grâce à GitHub OIDC
- `workflow_dispatch` avec choix de l'environnement et de l'action
- Environnements protégés et validation manuelle (approval gate)

## Architecture

```
Développeur ──► GitHub (workflow_dispatch : environnement + action)
                    │
                    ▼
           GitHub Actions ──OIDC──► AWS STS (rôle IAM temporaire)
                    │
   validate → plan → approval ⏸ → apply → configure → test → destroy
```

Détails complets : [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## Structure du dépôt

```
.
├── app/                        # Application Flask + Dockerfile
├── terraform/
│   ├── bootstrap/              # Bucket S3 (state) + OIDC + rôle IAM (exécuté une fois en local)
│   ├── modules/
│   │   ├── network/            # VPC, subnet, IGW, route table, security group
│   │   └── compute/            # AMI Ubuntu, key pair, EC2
│   ├── backend.tf  main.tf  providers.tf  variables.tf  outputs.tf
├── ansible/
│   ├── ansible.cfg  site.yml
│   └── roles/                  # common, docker, app
├── .github/workflows/
│   └── infra-pipeline.yml      # Workflow multi-jobs
└── docs/ARCHITECTURE.md
```

## Jobs du workflow

| Job | Rôle |
|---|---|
| `validate` | `terraform fmt`/`validate` et syntax-check Ansible |
| `plan` | Aperçu des changements Terraform |
| `approval` | Validation manuelle (environnement `approval`) |
| `apply` | Création de l'infrastructure (environnement `dev` ou `staging`) |
| `configure` | Ansible : installation de Docker et déploiement de l'app |
| `test` | Smoke test : `curl` sur `/health` |
| `destroy` | Suppression des ressources (s'exécute même en cas d'échec) |

## Prérequis

- Un compte AWS (région `eu-north-1`)
- Terraform >= 1.6, AWS CLI, Git
- Ansible (via WSL sous Windows) pour les tests locaux uniquement
- Un dépôt GitHub avec Actions activé

## Mise en place (une seule fois)

### 1. Bootstrap AWS (depuis ton PC)

Crée le bucket S3 du state, le fournisseur OIDC GitHub et le rôle IAM :

```bash
cd terraform/bootstrap
terraform init
terraform apply
```

Les variables `github_repo` et `state_bucket_name` se règlent dans
`terraform/bootstrap/variables.tf`.

> Le `sub` du jeton GitHub utilise désormais des identifiants numériques
> (`repo:<owner>@<id>/<repo>@<id>:...`). La condition du rôle accepte les deux formats.

### 2. Variable GitHub

Dans **Settings → Secrets and variables → Actions → Variables** (onglet
*Variables*, section *Repository variables*) :

| Nom | Valeur |
|---|---|
| `AWS_ROLE_ARN` | ARN du rôle créé (`terraform output github_role_arn` dans `bootstrap`) |

### 3. Environnements GitHub

Dans **Settings → Environments**, créer :

| Environnement | Protection |
|---|---|
| `dev` | aucune |
| `staging` | Required reviewers |
| `approval` | Required reviewers |

## Utilisation

**Actions → Infra Pipeline → Run workflow**, puis choisir :

| Input | Valeurs | Effet |
|---|---|---|
| `environment` | `dev`, `staging` | Environnement cible |
| `action` | `apply` | Cycle complet : validate → plan → approval → apply → configure → test → destroy |
| `action` | `destroy-only` | Détruit uniquement les ressources existantes |

Pendant un run `apply`, le pipeline s'arrête au job `approval` : cliquer sur
**Review deployments**, cocher l'environnement, puis **Approve and deploy**.

> Ne jamais lancer deux runs en même temps : `dev` et `staging` partagent le même state.

## Test en local (optionnel)

```powershell
# PowerShell, dans terraform/
terraform init
terraform apply
terraform output -raw public_ip
```

```bash
# WSL, dans ansible/
export ANSIBLE_CONFIG=$PWD/ansible.cfg
printf "[web]\n<IP> ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/iac-key\n" > inventory.ini
ansible-playbook site.yml
```

```powershell
terraform destroy   # toujours détruire après les tests
```

`terraform.tfvars` (clé publique SSH) et `inventory.ini` sont ignorés par Git.

## Sécurité

- **OIDC** : le pipeline obtient un rôle IAM temporaire, aucune clé AWS stockée.
- Le rôle n'est utilisable que par ce dépôt (condition `sub`).
- **Clé SSH éphémère** générée à chaque exécution (artifact conservé 1 jour).
- State Terraform dans S3 : versionné, chiffré, accès public bloqué, verrouillage `use_lockfile`.

## Limites connues et améliorations

- Rôle IAM en `AdministratorAccess` : à restreindre (moindre privilège).
- La clé privée transite par un artifact : préférer SSM Session Manager ou Vault en production.
- `dev` et `staging` partagent la même clé de state : prévoir une clé par environnement.
- SSH ouvert à `0.0.0.0/0` : à limiter à une plage d'IP.
- Vault non utilisé : OIDC suffit pour AWS, Vault serait une évolution.

## Nettoyage complet

Après le projet, pour ne laisser aucune trace dans AWS :

1. Vérifier qu'aucune EC2 ne tourne :
   `aws ec2 describe-instances --region eu-north-1 --filters "Name=instance-state-name,Values=running"`
2. Vider le bucket S3 du state (il est versionné), puis :
   `cd terraform/bootstrap && terraform destroy`