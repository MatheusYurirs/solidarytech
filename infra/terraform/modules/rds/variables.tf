variable "identifier" { type = string }
variable "db_name" { type = string }
variable "vpc_id" { type = string }
variable "subnet_group_name" { type = string }
variable "allowed_security_group_ids" { type = list(string) }

variable "password" {
  type      = string
  sensitive = true
  default   = null
}

variable "engine_version" {
  type    = string
  default = "16"
}

variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "allocated_storage" {
  type    = number
  default = 20
}

variable "multi_az" {
  type    = bool
  default = false
}

variable "backup_retention_days" {
  type    = number
  default = 1
}

variable "restore_backups_arn" {
  description = "DR: ARN dos backups automáticos replicados do banco de origem. Se informado, o banco é restaurado do ponto mais recente (point-in-time). null = banco normal."
  type        = string
  default     = null
}

variable "kms_key_id" {
  description = "Réplica cross-region criptografada: ARN da chave KMS na região de destino."
  type        = string
  default     = null
}
