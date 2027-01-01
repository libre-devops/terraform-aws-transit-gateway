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

  transit_gateway_name = "tgw-${var.short}-${var.loc}-${terraform.workspace}-001"

  # A VPC name ends in what the VPC is for, and so does the name of its attachment.
  cidr_blocks = {
    hub        = var.hub_cidr_block
    workload-a = cidrsubnet(var.workloads_cidr_block, 3, 0)
    workload-b = cidrsubnet(var.workloads_cidr_block, 3, 1)
  }
  workloads = ["workload-a", "workload-b"]

  vpc_names        = { for purpose in keys(local.cidr_blocks) : purpose => "vpc-${var.short}-${var.loc}-${terraform.workspace}-${purpose}" }
  attachment_names = { for purpose in keys(local.cidr_blocks) : purpose => "tgwa-${var.short}-${var.loc}-${terraform.workspace}-${purpose}" }

  # What every attachment here has in common.
  attachments = {
    for purpose, vpc_name in local.vpc_names : purpose => {
      transit_gateway = local.transit_gateway_name
      vpc_id          = module.vpc.ids[vpc_name]
      subnet_ids      = module.vpc.subnet_ids_by_route_table["${vpc_name}/private"]
    }
  }
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-transit-gateway"
    ManagedBy   = "Terraform"
  }
}

# Three VPCs, each with two subnets in two zones and no way out of its own.
module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  region = local.region
  tags   = module.tags.tags

  vpcs = {
    for purpose, vpc_name in local.vpc_names : vpc_name => {
      cidr_block = local.cidr_blocks[purpose]

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(local.cidr_blocks[purpose], 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(local.cidr_blocks[purpose], 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

# Complete call: a hub and two workloads. Each workload reaches the hub and not the other workload.
module "transit_gateway" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  transit_gateways = {
    (local.transit_gateway_name) = {
      description = "Hub and spoke network"

      route_tables = {
        # Where traffic from the hub is looked up. It learns the workloads' ranges from their attachments.
        hub = {}

        # Where traffic from a workload is looked up. It learns the hub's range, and sends the rest there too.
        workloads = {
          routes = {
            default = { destination_cidr_block = "0.0.0.0/0", attachment = local.attachment_names["hub"] }

            # Without this one the default route would take one workload's traffic for the other to the hub.
            workloads = { destination_cidr_block = var.workloads_cidr_block, blackhole = true }
          }
        }
      }

      timeouts = { create = "20m", update = "20m", delete = "20m" }
    }
  }

  vpc_attachments = merge(
    {
      (local.attachment_names["hub"]) = merge(local.attachments["hub"], {
        route_table  = "hub"
        propagate_to = ["workloads"]

        vpc_routes = {
          workloads = { route_table_id = module.vpc.route_table_ids["${local.vpc_names["hub"]}/private"], destination_cidr_block = var.workloads_cidr_block }
        }
      })
    },
    {
      for purpose in local.workloads : local.attachment_names[purpose] => merge(local.attachments[purpose], {
        route_table  = "workloads"
        propagate_to = ["hub"]

        vpc_routes = {
          default = { route_table_id = module.vpc.route_table_ids["${local.vpc_names[purpose]}/private"], destination_cidr_block = "0.0.0.0/0" }
        }
      })
    },
  )
}
