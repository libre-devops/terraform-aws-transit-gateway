# The zones of the region that every account has: Local Zones, which are opted in to, are left out.
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  transit_gateway_name = "tgw-${var.short}-${var.loc}-${terraform.workspace}-min-001"
  vpc_name             = "vpc-${var.short}-${var.loc}-${terraform.workspace}-001"
}

module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(var.cidr_block, 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

# Minimal call: one transit gateway with one route table, and a VPC that is looked up in it and propagates
# to it. The environment comes from the Terraform workspace (terraform.workspace), not a variable.
module "transit_gateway" {
  source = "../../"

  transit_gateways = {
    (local.transit_gateway_name) = {
      route_tables = { main = {} }
      timeouts     = { create = "20m", delete = "20m" }
    }
  }

  vpc_attachments = {
    "tgwa-${var.short}-${var.loc}-${terraform.workspace}-001" = {
      transit_gateway = local.transit_gateway_name
      vpc_id          = module.vpc.ids[local.vpc_name]
      subnet_ids      = module.vpc.subnet_ids_by_route_table["${local.vpc_name}/private"]
      route_table     = "main"
      propagate_to    = ["main"]
    }
  }
}
