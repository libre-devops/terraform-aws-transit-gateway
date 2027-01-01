<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

**Billed while it exists:** each of the three VPC attachments is charged
[by the hour, and for each GB it sends](https://aws.amazon.com/transit-gateway/pricing/). Nothing else in it
is.

A hub and two workloads, each a VPC with two private subnets in two zones. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies
the stack then always destroys it.

| From | To | Result |
|------|----|--------|
| A workload | The hub | Arrives: the `workloads` route table learns the hub's range. |
| The hub | A workload | Arrives: the `hub` route table learns the range of each workload. |
| A workload | The other workload | Dropped by the blackhole route for `workloads_cidr_block`. |
| A workload | Anywhere else | Goes to the hub, which has no way out in this example. |

Each VPC sends its traffic to the transit gateway with a route in its own private route table, from
`vpc_routes`: the hub for `workloads_cidr_block`, and a workload for everything outside its own range. A
security group still has to let the traffic in.

The plan warns that the VPCs have no flow logs, which test VPCs can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.56.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.56.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_transit_gateway"></a> [transit\_gateway](#module\_transit\_gateway) | ../../ | n/a |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_hub_cidr_block"></a> [hub\_cidr\_block](#input\_hub\_cidr\_block) | IPv4 range of the hub VPC. It must not overlap with workloads\_cidr\_block. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |
| <a name="input_workloads_cidr_block"></a> [workloads\_cidr\_block](#input\_workloads\_cidr\_block) | IPv4 range that the workload VPCs are cut from: each one takes an eighth of it. | `string` | `"10.8.0.0/13"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of transit gateway name to id. |
| <a name="output_route_table_ids"></a> [route\_table\_ids](#output\_route\_table\_ids) | Map of transit gateway and route table to id. |
| <a name="output_vpc_attachment_ids"></a> [vpc\_attachment\_ids](#output\_vpc\_attachment\_ids) | Map of VPC attachment name to id. |
<!-- END_TF_DOCS -->
