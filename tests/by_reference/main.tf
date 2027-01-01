# A caller of the module whose references are not known until apply: the VPCs, the prefix list and a VPN
# connection that needs the id of the transit gateway are made in the same run, and a second call attaches
# a VPC that the first one accepts. The aws provider is declared here so that the mocked one is passed
# down.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource "aws_vpc" "this" {
  for_each = { app = "10.0.0.0/16", shared = "10.1.0.0/16" }

  cidr_block = each.value
}

resource "aws_subnet" "this" {
  for_each = { app-a = "10.0.0.0/24", app-b = "10.0.1.0/24", shared-a = "10.1.0.0/24", shared-b = "10.1.1.0/24" }

  vpc_id     = aws_vpc.this[split("-", each.key)[0]].id
  cidr_block = each.value
}

resource "aws_route_table" "this" {
  vpc_id = aws_vpc.this["app"].id
}

resource "aws_ec2_managed_prefix_list" "this" {
  name           = "pl-ldo-euw2-tst-001"
  address_family = "IPv4"
  max_entries    = 1
}

resource "aws_customer_gateway" "this" {
  type       = "ipsec.1"
  ip_address = "198.51.100.10"
  bgp_asn    = 65000
}

resource "aws_vpn_connection" "this" {
  type                = "ipsec.1"
  customer_gateway_id = aws_customer_gateway.this.id
  transit_gateway_id  = module.transit_gateway.ids["tgw-ldo-euw2-tst-001"]
}

module "transit_gateway" {
  source = "../../"

  transit_gateways = {
    "tgw-ldo-euw2-tst-001" = {
      route_tables = {
        main = {
          routes = {
            office  = { destination_cidr_block = "192.168.0.0/16", attachment = "vpn" }
            partner = { prefix_list_id = aws_ec2_managed_prefix_list.this.id, attachment = "vpn" }
            shared  = { destination_cidr_block = "10.1.0.0/16", attachment = "tgwa-ldo-euw2-tst-shared" }
          }
        }
      }
    }
  }

  vpc_attachments = {
    "tgwa-ldo-euw2-tst-app" = {
      transit_gateway = "tgw-ldo-euw2-tst-001"
      vpc_id          = aws_vpc.this["app"].id
      subnet_ids      = [for name in ["app-a", "app-b"] : aws_subnet.this[name].id]
      route_table     = "main"
      propagate_to    = ["main"]

      vpc_routes = {
        office  = { route_table_id = aws_route_table.this.id, destination_cidr_block = "192.168.0.0/16" }
        partner = { route_table_id = aws_route_table.this.id, destination_prefix_list_id = aws_ec2_managed_prefix_list.this.id }
      }
    }
  }

  accepted_vpc_attachments = {
    "tgwa-ldo-euw2-tst-shared" = {
      transit_gateway_attachment_id = module.other_account.vpc_attachment_ids["tgwa-ldo-euw2-tst-shared"]
      transit_gateway               = "tgw-ldo-euw2-tst-001"
      route_table                   = "main"
      propagate_to                  = ["main"]
    }
  }

  attachment_routing = {
    vpn = {
      transit_gateway_attachment_id = aws_vpn_connection.this.transit_gateway_attachment_id
      transit_gateway               = "tgw-ldo-euw2-tst-001"
      route_table                   = "main"
      propagate_to                  = ["main"]
    }
  }
}

# What another account does with a transit gateway that is shared with it.
module "other_account" {
  source = "../../"

  vpc_attachments = {
    "tgwa-ldo-euw2-tst-shared" = {
      transit_gateway_id = module.transit_gateway.ids["tgw-ldo-euw2-tst-001"]
      vpc_id             = aws_vpc.this["shared"].id
      subnet_ids         = [for name in ["shared-a", "shared-b"] : aws_subnet.this[name].id]
    }
  }
}

output "accepted_vpc_attachments" {
  description = "The module's accepted_vpc_attachments output."
  sensitive   = true
  value       = module.transit_gateway.accepted_vpc_attachments
}

output "ids" {
  description = "The module's ids output."
  value       = module.transit_gateway.ids
}

output "shared_vpc_attachments" {
  description = "The vpc_attachments output of the call that attaches to a transit gateway made elsewhere."
  sensitive   = true
  value       = module.other_account.vpc_attachments
}

output "vpc_attachments" {
  description = "The module's vpc_attachments output."
  sensitive   = true
  value       = module.transit_gateway.vpc_attachments
}

output "vpc_ids" {
  description = "Map of VPC to id."
  value       = { for name, vpc in aws_vpc.this : name => vpc.id }
}
