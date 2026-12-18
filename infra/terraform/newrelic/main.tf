# Etapa 7 (PDF p.5): AIOps com Applied Intelligence do New Relic.
# Três condições com limiar "baseline" (detecção de anomalia): o New Relic aprende o padrão
# do sinal e alerta quando ele sai da faixa esperada, mesmo antes de violar o SLO.

locals {
  # Spans de servidor do registro de doações (mesmo escopo dos SLIs em docs/sre/README.md).
  span_filter = "FROM Span WHERE service.name = '${var.service_name}' AND http.request.method = 'POST'"
}

resource "newrelic_alert_policy" "aiops" {
  name                = "SolidaryTech - AIOps ${var.service_name}"
  incident_preference = "PER_CONDITION"
}

resource "newrelic_nrql_alert_condition" "error_rate" {
  policy_id                    = newrelic_alert_policy.aiops.id
  type                         = "baseline"
  name                         = "Taxa de erro anômala (${var.service_name})"
  description                  = "Erros 5xx fora do padrão aprendido. Detecção preditiva (AIOps)."
  enabled                      = true
  baseline_direction           = "upper_only"
  aggregation_window           = 60
  aggregation_method           = "event_flow"
  aggregation_delay            = 120
  violation_time_limit_seconds = 86400

  nrql {
    query = "SELECT percentage(count(*), WHERE numeric(http.response.status_code) >= 500) ${local.span_filter}"
  }

  critical {
    operator              = "above"
    threshold             = 3
    threshold_duration    = 300
    threshold_occurrences = "all"
  }
}

resource "newrelic_nrql_alert_condition" "latency_p95" {
  policy_id                    = newrelic_alert_policy.aiops.id
  type                         = "baseline"
  name                         = "Latência p95 anômala (${var.service_name})"
  description                  = "Lentidão crescente, detectada antes de violar o SLO de 300 ms."
  enabled                      = true
  baseline_direction           = "upper_only"
  aggregation_window           = 60
  aggregation_method           = "event_flow"
  aggregation_delay            = 120
  violation_time_limit_seconds = 86400

  nrql {
    query = "SELECT percentile(duration.ms, 95) ${local.span_filter}"
  }

  critical {
    operator              = "above"
    threshold             = 3
    threshold_duration    = 300
    threshold_occurrences = "all"
  }
}

resource "newrelic_nrql_alert_condition" "donation_volume" {
  policy_id                    = newrelic_alert_policy.aiops.id
  type                         = "baseline"
  name                         = "Volume de doações anômalo (${var.service_name})"
  description                  = "Doações que param de chegar (queda) ou pico incomum."
  enabled                      = true
  baseline_direction           = "upper_and_lower"
  aggregation_window           = 60
  aggregation_method           = "event_flow"
  aggregation_delay            = 120
  violation_time_limit_seconds = 86400

  nrql {
    query = "SELECT count(*) ${local.span_filter}"
  }

  critical {
    operator              = "above"
    threshold             = 3
    threshold_duration    = 300
    threshold_occurrences = "all"
  }
}

# Notificação por e-mail (fase de detecção do ciclo de vida do incidente, docs/itsm).
resource "newrelic_notification_destination" "email" {
  name = "SolidaryTech - e-mail do time"
  type = "EMAIL"

  property {
    key   = "email"
    value = var.alert_email
  }
}

resource "newrelic_notification_channel" "email" {
  name           = "SolidaryTech - incidentes (e-mail)"
  type           = "EMAIL"
  destination_id = newrelic_notification_destination.email.id
  product        = "IINT"

  property {
    key   = "subject"
    value = "[SolidaryTech] {{ issueTitle }}"
  }
}

resource "newrelic_workflow" "incidents" {
  name                  = "SolidaryTech - incidentes"
  muting_rules_handling = "NOTIFY_ALL_ISSUES"

  issues_filter {
    name = "policy-aiops"
    type = "FILTER"

    predicate {
      attribute = "labels.policyIds"
      operator  = "EXACTLY_MATCHES"
      values    = [newrelic_alert_policy.aiops.id]
    }
  }

  destination {
    channel_id = newrelic_notification_channel.email.id
  }
}
