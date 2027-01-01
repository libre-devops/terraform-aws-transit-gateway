<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

**Billed while it exists:** the VPC attachment is charged
[by the hour, and for each GB it sends](https://aws.amazon.com/transit-gateway/pricing/). Nothing else in it
is.

The smallest useful call to this module: one transit gateway with one route table, and a VPC with two private
subnets in two zones attached to it. The VPC's traffic is looked up in that route table, which
learns the VPC's range. A second VPC attached in the same way reaches this one once each of them has a route
to the transit gateway in `vpc_routes`. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies the stack then always
destroys it. A transit gateway takes a few minutes to make, and a few more to delete.

The plan warns that the VPC has no flow log, which a test VPC can do without.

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
| <a name="module_transit_gateway"></a> [transit\_gateway](#module\_transit\_gateway) | ../../ | n/a |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cidr_block"></a> [cidr\_block](#input\_cidr\_block) | IPv4 range of the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of transit gateway name to id. |
| <a name="output_route_table_ids"></a> [route\_table\_ids](#output\_route\_table\_ids) | Map of transit gateway and route table to id. |
| <a name="output_vpc_attachment_ids"></a> [vpc\_attachment\_ids](#output\_vpc\_attachment\_ids) | Map of VPC attachment name to id. |
<!-- END_TF_DOCS -->
