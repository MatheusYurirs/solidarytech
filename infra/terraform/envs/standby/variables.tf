variable "aws_region" {
  type    = string
  default = "us-west-2"
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "donation_db_source_arn" {
  description = "ARN do donation-db primário (output donation_db_arn do env primary)."
  type        = string
  default     = null
}

variable "promote_donation_db" {
  description = "Failover: true promove a réplica (TF_VAR_promote_donation_db=true, usado pelo scripts/dr-failover.sh)."
  type        = bool
  default     = false
}
