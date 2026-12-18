output "eks_cluster_name" { value = module.platform.eks_cluster_name }
output "ngo_db_endpoint" { value = module.platform.ngo_db_endpoint }
output "donation_db_endpoint" { value = module.platform.donation_db_endpoint }
output "dynamodb_table" { value = module.platform.dynamodb_table }
output "sqs_url" { value = module.platform.sqs_url }

# Guardado no state do standby (bucket em us-west-2): no desastre, o state do primário
# (bucket em us-east-1) pode estar inacessível, e o failover precisa deste ARN.
output "donation_db_source_arn" { value = var.donation_db_source_arn }
output "donation_db_is_replica" { value = var.donation_db_source_arn != null && !var.promote_donation_db }
