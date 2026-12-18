output "policy_id" { value = newrelic_alert_policy.aiops.id }
output "conditions" {
  value = [
    newrelic_nrql_alert_condition.error_rate.name,
    newrelic_nrql_alert_condition.latency_p95.name,
    newrelic_nrql_alert_condition.donation_volume.name,
  ]
}
