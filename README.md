# AWS Infrastructure with Terraform (VPC, Custom AMI, ALB, ASG & Netdata)

Infrastructure AWS complète déployée avec Terraform et AWS CLI dans le cadre du Master CCM2.

## Structure du dépôt

```text
.
├── terraform-aws-vpc/          # VPC, subnets publics/privés (multi-AZ), IGW, NAT Gateways et routes
├── terraform-ec2/              # Instance EC2 Ubuntu 26.04 LTS temporaire pour construire l'AMI custom
├── scripts/
│   ├── create_ami.sh           # Déploie Nginx (:8080), restaurant-landingpage et Netdata (:19999) puis crée l'AMI
│   └── create_ec2.sh           # Provisioning EC2 simple via AWS CLI
└── terraform-aws-autoscaling/  # ALB public (:80 & :19999), Target Groups, ASG privé, Launch Template et CloudWatch
```

## Prérequis

- [Terraform](https://developer.hashicorp.com/terraform/install) (`>= 1.0`)
- [AWS CLI v2](https://aws.amazon.com/cli/) configuré (`~/.aws/credentials`)
- Clé SSH AWS (`vockey.pem`) stockée **en dehors** du dépôt (par exemple `~/.ssh/vockey.pem`)

## Ordre de déploiement

### 1. Déployer le réseau (VPC)
```bash
cd terraform-aws-vpc
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform apply
```

### 2. Construire l'AMI custom (Nginx + Restaurant Landing Page + Netdata)
```bash
cd terraform-ec2
terraform init
terraform apply

cd ..
KEY_FILE=~/.ssh/vockey.pem ./scripts/create_ami.sh

# Détruire la VM temporaire de build une fois l'AMI disponible
cd terraform-ec2
terraform destroy
```

### 3. Déployer l'ALB, l'Auto Scaling Group et le monitoring Netdata
```bash
cd terraform-aws-autoscaling
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform apply
```

Les URLs publiques (`alb_url` sur le port `80` et `netdata_url` sur le port `19999`) s'affichent dans les outputs Terraform.
