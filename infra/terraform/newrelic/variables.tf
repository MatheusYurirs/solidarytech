variable "newrelic_account_id" {
  description = "ID da conta New Relic (a mesma da license key usada no k8s-bootstrap.sh)."
  type        = number
}

variable "newrelic_api_key" {
  description = "User API key (NRAK-...). Não é a license key."
  type        = string
  sensitive   = true
}

variable "newrelic_region" {
  description = "US ou EU (região da conta New Relic)."
  type        = string
  default     = "US"
}

variable "alert_email" {
  description = "E-mail que recebe as notificações de incidente (workflow)."
  type        = string
}

variable "service_name" {
  description = "service.name do serviço monitorado nos spans."
  type        = string
  default     = "donation-service"
}
