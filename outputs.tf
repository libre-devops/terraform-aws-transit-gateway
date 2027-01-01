output "accepted_vpc_attachments" {
  description = "Map of attachment name to the full resource of each accepted VPC attachment. Sensitive, because it has the id of the account that owns the VPC."
  sensitive   = true
  value       = aws_ec2_transit_gateway_vpc_attachment_accepter.this
}

output "arns" {
  description = "Map of transit gateway name to ARN: what an AWS RAM share takes."
  value       = { for name, gateway in aws_ec2_transit_gateway.this : name => gateway.arn }
}

output "association_default_route_table_ids" {
  description = "Map of transit gateway name to the id of the route table that new attachments are associated with by themselves. Empty unless a default route table setting is enable."
  value       = { for name, gateway in aws_ec2_transit_gateway.this : name => gateway.association_default_route_table_id }
}

output "ids" {
  description = "Map of transit gateway name to id: what a VPN connection takes as transit_gateway_id."
  value       = { for name, gateway in aws_ec2_transit_gateway.this : name => gateway.id }
}

output "propagation_default_route_table_ids" {
  description = "Map of transit gateway name to the id of the route table that learns the routes of new attachments by itself. Empty unless a default route table setting is enable."
  value       = { for name, gateway in aws_ec2_transit_gateway.this : name => gateway.propagation_default_route_table_id }
}

output "route_table_ids" {
  description = "Map of `<transit gateway>/<route table>` to id."
  value       = { for key, table in aws_ec2_transit_gateway_route_table.this : key => table.id }
}

output "transit_gateways" {
  description = "Map of transit gateway name to the full transit gateway resource. Sensitive, because it has the id of the account that owns the transit gateway."
  sensitive   = true
  value       = aws_ec2_transit_gateway.this
}

output "vpc_attachment_ids" {
  description = "Map of attachment name to id, for each of vpc_attachments: what the owner of a shared transit gateway takes in accepted_vpc_attachments."
  value       = { for name, attachment in aws_ec2_transit_gateway_vpc_attachment.this : name => attachment.id }
}

output "vpc_attachments" {
  description = "Map of attachment name to the full VPC attachment resource. Sensitive, because it has the id of the account that owns the VPC."
  sensitive   = true
  value       = aws_ec2_transit_gateway_vpc_attachment.this
}
