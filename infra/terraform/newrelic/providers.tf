# Chave e conta vêm de variáveis de ambiente (nunca no Git):
#   TF_VAR_newrelic_api_key     (User API key, começa com NRAK-)
#   TF_VAR_newrelic_account_id
provider "newrelic" {
  account_id = var.newrelic_account_id
  api_key    = var.newrelic_api_key
  region     = var.newrelic_region
}
