# Composição completa da plataforma SolidaryTech.
# O MESMO módulo sobe a região primária e o standby (DR opção B): só mudam as variáveis.

data "aws_caller_identity" "current" {}

# Chave gerenciada do RDS na região deste ambiente. Necessária quando o donation-db
# é réplica cross-region de um banco criptografado (standby).
data "aws_kms_key" "rds" {
  key_id = "alias/aws/rds"
}

module "network" {
  source       = "../network"
  project_name = var.project_name
  vpc_cidr     = var.vpc_cidr
}

module "eks" {
  source             = "../eks"
  project_name       = var.project_name
  public_subnet_ids  = module.network.public_subnet_ids
  private_subnet_ids = module.network.private_subnet_ids
  tags               = var.tags
  kubernetes_version = var.kubernetes_version
  instance_types     = var.node_instance_types
  min_nodes          = var.node_min
  desired_nodes      = var.node_desired
  max_nodes          = var.node_max
}

resource "aws_db_subnet_group" "main" {
  name       = "${var.project_name}-db-subnets"
  subnet_ids = module.network.private_subnet_ids
}

# Banco de ONGs: importante, mas fora do hot path.
module "ngo_db" {
  source                     = "../rds"
  identifier                 = "${var.project_name}-ngo-db"
  db_name                    = "ngo_db"
  password                   = var.db_password
  vpc_id                     = module.network.vpc_id
  subnet_group_name          = aws_db_subnet_group.main.name
  allowed_security_group_ids = [module.eks.cluster_security_group_id]
}

# DR (standby): replica continuamente os backups automáticos do donation-db da região primária
# (inclui os logs de transação, ~5 min). A réplica de leitura entre regiões é bloqueada no AWS Academy.
resource "aws_db_instance_automated_backups_replication" "donation" {
  count                  = var.donation_db_source_arn != null ? 1 : 0
  source_db_instance_arn = var.donation_db_source_arn
  kms_key_id             = data.aws_kms_key.rds.arn
  retention_period       = 7
}

# Banco de doações: HOT PATH. Backup de 7 dias. No standby só é criado no failover (restore do
# ponto mais recente dos backups replicados, RPO ~5 min); antes disso, só a replicação existe.
module "donation_db" {
  count                      = (var.donation_db_source_arn == null || var.donation_db_promote) ? 1 : 0
  source                     = "../rds"
  identifier                 = "${var.project_name}-donation-db"
  db_name                    = "donation_db"
  password                   = var.db_password
  vpc_id                     = module.network.vpc_id
  subnet_group_name          = aws_db_subnet_group.main.name
  allowed_security_group_ids = [module.eks.cluster_security_group_id]
  multi_az                   = var.donation_multi_az
  backup_retention_days      = 7
  restore_backups_arn        = var.donation_db_source_arn != null ? aws_db_instance_automated_backups_replication.donation[0].id : null
  kms_key_id                 = var.donation_db_source_arn != null ? data.aws_kms_key.rds.arn : null
}

module "dynamodb" {
  source = "../dynamodb"
}

module "sqs" {
  source       = "../sqs"
  project_name = var.project_name
}

module "ecr" {
  count               = var.create_ecr ? 1 : 0
  source              = "../ecr"
  project_name        = var.project_name
  services            = ["ngo-service", "donation-service", "volunteer-service"]
  registry_id         = data.aws_caller_identity.current.account_id
  replication_regions = var.ecr_replication_regions
}
