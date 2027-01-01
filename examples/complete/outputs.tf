output "ids" {
  description = "Map of transit gateway name to id."
  value       = module.transit_gateway.ids
}

output "route_table_ids" {
  description = "Map of transit gateway and route table to id."
  value       = module.transit_gateway.route_table_ids
}

output "vpc_attachment_ids" {
  description = "Map of VPC attachment name to id."
  value       = module.transit_gateway.vpc_attachment_ids
}
