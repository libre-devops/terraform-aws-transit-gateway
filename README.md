<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS Transit Gateway

Transit gateways keyed by name, with their route tables, VPC attachments and routes: a hub where nothing reaches anything until a route table says so.

[![CI](https://github.com/libre-devops/terraform-aws-transit-gateway/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-transit-gateway/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-transit-gateway?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-transit-gateway/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-transit-gateway)](./LICENSE)

---

## Overview

[A transit gateway](https://docs.aws.amazon.com/vpc/latest/tgw/what-is-transit-gateway.html) is a router in
one Region that VPCs, VPN connections and other networks attach to. The key of the `transit_gateways` map is
the transit gateway's name, which becomes its `Name` tag. The VPCs are in a variable of their own,
`vpc_attachments`.

| Setting | Default | Why |
|---------|---------|-----|
| `default_route_table_association`, `default_route_table_propagation` | `disable` | [AWS has both on](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_TransitGatewayRequestOptions.html), which puts every attachment on one route table that learns every route, so everything reaches everything. Here an attachment reaches nothing until it has a `route_table`. |
| `auto_accept_shared_attachments` | `disable` | An attachment another account asks for waits until it is in `accepted_vpc_attachments`. |
| `dns_support` | `enable` | The default of AWS. A public DNS name of an instance [answers with its private address](https://docs.aws.amazon.com/vpc/latest/tgw/create-tgw.html) from another attached VPC. |
| `vpn_ecmp_support` | `enable` | The default of AWS. Traffic is spread over the tunnels of VPN connections that use BGP. |
| `multicast_support` | `disable` | The default of AWS. |
| `amazon_side_asn` | left to AWS | 64512. [Give each transit gateway its own](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-best-design-practices.html) when they are to be connected. |
| `encryption_support` | left to AWS | Off. It [encrypts the traffic between VPCs](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-encryption-support.html) that enforce VPC Encryption Control, and turning it on can take 14 days. |
| `security_group_referencing_support` | left to AWS | Off. It lets an inbound rule [name a security group in another attached VPC](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html). |
| `transit_gateway_cidr_blocks` | left to AWS | None. They are the addresses for Connect peers, private IP VPNs and Client VPN. |

A VPC attachment has the defaults of AWS too: `dns_support` on, `ipv6_support` and `appliance_mode_support`
off. Each default can be changed. The module warns at plan when a default route table is on, when shared
attachments are accepted automatically, and when an attachment has one subnet or no route table.

The outputs are maps keyed by name: `ids`, `arns`, `route_table_ids` (keyed
`<transit gateway>/<route table>`), `vpc_attachment_ids`, `association_default_route_table_ids` and
`propagation_default_route_table_ids`. `transit_gateways`, `vpc_attachments` and `accepted_vpc_attachments`
hold the full resources. Those three are sensitive, because they have account ids in them.

### Who reaches whom

Three things [decide where a packet goes](https://docs.aws.amazon.com/vpc/latest/tgw/how-transit-gateways-work.html):

| Input | What it says |
|-------|--------------|
| `route_table` of an attachment | The one route table that traffic from the attachment is looked up in. |
| `propagate_to` of an attachment | The route tables that learn the ranges of its VPC. |
| `routes` of a route table | The static routes: to an attachment, or `blackhole = true` to drop the traffic. |

The most specific route wins, and for the same range a static route wins over a learned one. So with a hub
on one route table and the workloads on another, each propagating to the other's, a workload reaches the hub
and not another workload. [`examples/complete`](./examples/complete) is that network.

A default route from the workloads to the hub needs
[a blackhole route](https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-nat-igw.html) for the
workloads' own range beside it. Without one, traffic for another workload follows the default route, and
whatever routes traffic in the hub can send it on.

`destination_cidr_block` has to be known at plan. `prefix_list_id` can come from the same apply.

### The VPC's own routes

A subnet sends nothing to the transit gateway until
[its route table has a route there](https://docs.aws.amazon.com/vpc/latest/tgw/how-transit-gateways-work.html),
and AWS takes that route
[only once a VPC is attached](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html). So it is
in `vpc_routes` of the attachment, with `route_table_id` from the VPC's module, and waits for the attachment.

Only the Availability Zones with a subnet in `subnet_ids` reach the transit gateway, and each zone takes one.
AWS suggests [a small subnet of its own](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-best-design-practices.html)
for the attachment in each zone, such as a /28. VPCs with overlapping ranges
[do not learn each other's routes](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html).

`appliance_mode_support = "enable"` is for a VPC with a stateful firewall: it
[keeps both directions of a flow in one zone](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html).

### VPN connections and other attachments made elsewhere

`attachment_routing` gives a route table to an attachment that this module does not make. A VPN connection
needs the id of the transit gateway first, and the module can take its attachment back in the same apply:

```hcl
  attachment_routing = {
    office = {
      transit_gateway_attachment_id = module.vpn_connection.transit_gateway_attachment_ids["vpn-ldo-euw2-prd-office"]
      transit_gateway               = "tgw-ldo-euw2-prd-001"
      route_table                   = "hub"
      propagate_to                  = ["workloads"]
    }
  }
```

A route then goes to it with `attachment = "office"`. The attachment id written in the route itself makes a
cycle that Terraform refuses, so use `transit_gateway_attachment_id` there only for an attachment that does
not come from this transit gateway's id.

### Two accounts

The account that owns the transit gateway shares it with AWS RAM:
[terraform-aws-ram-resource-share](https://github.com/libre-devops/terraform-aws-ram-resource-share). The other
account attaches its VPC with `transit_gateway_id`, and gives the attachment's id back:

1. In the other account, `vpc_attachments` with `transit_gateway_id`. The attachment is
   [pending acceptance](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html), and no
   traffic goes through it.
2. In the owner's account, `accepted_vpc_attachments` with the attachment's id, `transit_gateway`,
   `route_table` and `propagate_to`.
3. In the other account, `vpc_routes`, in a second apply once the attachment is accepted.

Only [the owner can change the route tables](https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-share.html),
so an attachment with `transit_gateway_id` takes no `route_table`, and the two
`transit_gateway_default_route_table_` settings are not sent for it. When the transit gateway is in the same
account, and only made by another call, set both to `false` to keep the attachment off its default route tables.

Taking an entry out of `accepted_vpc_attachments` deletes the attachment, for both accounts.

### Changes that replace or refuse

- Changing `multicast_support`, or turning a default route table setting from `disable` to `enable`, makes a
  new transit gateway. AWS [does not delete one that has attachments](https://docs.aws.amazon.com/vpc/latest/tgw/delete-tgw.html),
  so the ones this module does not make have to go first.
- `amazon_side_asn` [cannot change](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_ModifyTransitGatewayOptions.html)
  while the transit gateway has a VPN, Connect or Direct Connect attachment.
- `encryption_support` does not work with `security_group_referencing_support` or `multicast_support`, and the
  plan refuses them together.

### Quotas and cost

Each attachment is [billed by the hour, and for each GB](https://aws.amazon.com/transit-gateway/pricing/)
that it sends to the transit gateway. A started hour counts as a whole one. The account that owns a VPC
pays for its attachment.
The [default quotas](https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-quotas.html) are 5 transit
gateways in an account, and 20 route tables and 10,000 routes on each. A VPC has one attachment to a transit
gateway, and a transit gateway takes 5,000.

### Not in this module

- The VPCs and their subnets: [terraform-aws-vpc](https://github.com/libre-devops/terraform-aws-vpc).
- VPN connections: [terraform-aws-vpn-connection](https://github.com/libre-devops/terraform-aws-vpn-connection).
- Peering attachments, to a transit gateway in another Region or account.
- Connect attachments, for SD-WAN appliances.
- Multicast domains, policy tables and metering policies.
- `aws_ec2_transit_gateway_default_route_table_association` and
  `aws_ec2_transit_gateway_default_route_table_propagation`, which make a route table the default one.
- Direct Connect gateway associations.
- Sharing the transit gateway with other accounts:
  [terraform-aws-ram-resource-share](https://github.com/libre-devops/terraform-aws-ram-resource-share).

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| [Virtual WAN hub](https://learn.microsoft.com/azure/virtual-wan/virtual-wan-about), or a hub virtual network with a gateway | Transit gateway | Both are in one region. |
| Virtual network connection to a hub, or [peering with gateway transit](https://learn.microsoft.com/azure/virtual-network/virtual-network-peering-overview) | VPC attachment | `vpc_attachments`. The attachment is in subnets of the VPC, one for each Availability Zone. |
| [Hub route table](https://learn.microsoft.com/azure/virtual-wan/about-virtual-hub-routing) | Transit gateway route table | `route_tables`. Every connection to a virtual hub uses its Default route table unless told otherwise. Here there is no default one. |
| Associated route table of a connection | Route table association | `route_table`. One for each connection or attachment on both sides. |
| Propagating a connection to route tables and labels | Route table propagation | `propagate_to`. AWS has no labels, so each route table is named. |
| Static route in a hub route table | Transit gateway route | `routes` |
| [User-defined route](https://learn.microsoft.com/azure/virtual-network/virtual-networks-udr-overview) to the hub in a spoke's route table | VPC route to the transit gateway | `vpc_routes`. Virtual WAN writes its routes into the spokes by itself. AWS does not. |
| VPN site and ExpressRoute connection on the hub | VPN and Direct Connect attachments | [terraform-aws-vpn-connection](https://github.com/libre-devops/terraform-aws-vpn-connection) makes the VPN one, and `attachment_routing` routes it. |
| Virtual network peering, with no hub | VPC peering | Not in this module. |
| [Routing intent](https://learn.microsoft.com/azure/virtual-wan/how-to-routing-policies) and a [secured virtual hub](https://learn.microsoft.com/azure/firewall-manager/secured-virtual-hub) | Appliance mode, with an inspection VPC | `appliance_mode_support` is here. The firewall is not. |

Libre DevOps Azure module: none yet.

## Usage

```hcl
module "transit_gateway" {
  source  = "libre-devops/transit-gateway/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  transit_gateways = {
    "tgw-ldo-euw2-prd-001" = {
      route_tables = {
        hub       = {}
        workloads = {}
      }
    }
  }

  vpc_attachments = {
    "tgwa-ldo-euw2-prd-app" = {
      transit_gateway = "tgw-ldo-euw2-prd-001"
      vpc_id          = module.vpc.ids[local.vpc_name]
      subnet_ids      = module.vpc.subnet_ids_by_route_table["${local.vpc_name}/private"]
      route_table     = "workloads"
      propagate_to    = ["hub"]

      vpc_routes = {
        internal = {
          route_table_id         = module.vpc.route_table_ids["${local.vpc_name}/private"]
          destination_cidr_block = "10.0.0.0/8"
        }
      }
    }
  }
}
```

`module.transit_gateway.ids["tgw-ldo-euw2-prd-001"]` is what `libre-devops/vpn-connection/aws` takes as
`transit_gateway_id`.

## Examples

- [`examples/minimal`](./examples/minimal) - one VPC on one route table.
- [`examples/complete`](./examples/complete) - a hub and two workloads, where the workloads reach the hub and
  not each other.

Both are billed by the hour for each attachment while they exist.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the transit gateways this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a transit gateway comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `default_route_table_association_is_off` | `aws_ec2_transit_gateway` | Set `default_route_table_association` to `disable`. |
| `default_route_table_propagation_is_off` | `aws_ec2_transit_gateway` | Set `default_route_table_propagation` to `disable`. |
| `shared_attachments_are_not_accepted_automatically` | `aws_ec2_transit_gateway` | Set `auto_accept_shared_attachments` to `disable`. |
| `transit_gateway_has_a_name` | `aws_ec2_transit_gateway` | Set a `Name` tag: a transit gateway has no other name than its id. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.26.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.26.0, < 7.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_ec2_transit_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway) | resource |
| [aws_ec2_transit_gateway_prefix_list_reference.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_prefix_list_reference) | resource |
| [aws_ec2_transit_gateway_route.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route) | resource |
| [aws_ec2_transit_gateway_route_table.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table) | resource |
| [aws_ec2_transit_gateway_route_table_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table_association) | resource |
| [aws_ec2_transit_gateway_route_table_propagation.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table_propagation) | resource |
| [aws_ec2_transit_gateway_vpc_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment) | resource |
| [aws_ec2_transit_gateway_vpc_attachment_accepter.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment_accepter) | resource |
| [aws_route.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_accepted_vpc_attachments"></a> [accepted\_vpc\_attachments](#input\_accepted\_vpc\_attachments) | VPC attachments to accept, keyed by name, which becomes the Name tag. Each one was asked for by<br/>another account on a transit gateway of this account that is shared with it, and carries nothing<br/>until it is accepted. transit\_gateway\_attachment\_id is the id of the attachment, which the other<br/>account has.<br/><br/>transit\_gateway, route\_table, propagate\_to, replace\_existing\_association and the two<br/>transit\_gateway\_default\_route\_table\_ settings work as in vpc\_attachments. transit\_gateway is a key of<br/>transit\_gateways, and only route\_table and propagate\_to need it. Without it the attachment does not<br/>join the default route tables of its gateway.<br/><br/>Taking an entry out deletes the attachment, for the other account as well. tags are added to the<br/>module's tags. | <pre>map(object({<br/>    transit_gateway_attachment_id = string<br/>    transit_gateway               = optional(string)<br/><br/>    route_table                  = optional(string)<br/>    propagate_to                 = optional(set(string), [])<br/>    replace_existing_association = optional(bool, false)<br/><br/>    transit_gateway_default_route_table_association = optional(bool)<br/>    transit_gateway_default_route_table_propagation = optional(bool)<br/><br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_attachment_routing"></a> [attachment\_routing](#input\_attachment\_routing) | Routing of attachments made elsewhere, keyed by a name of your own: a VPN connection, a peering or a<br/>Direct Connect gateway on a transit gateway of this call, or a VPC attachment from another call. Each<br/>one takes transit\_gateway\_attachment\_id, by reference, and transit\_gateway, a key of<br/>transit\_gateways.<br/><br/>route\_table and propagate\_to work as in vpc\_attachments, and a route can name the entry in<br/>attachment. A peering attachment propagates nothing, so it takes static routes only.<br/>replace\_existing\_association takes the attachment off the route table it is on. Unset means true when<br/>the transit gateway puts its attachments on its default route table, and false when it does not.<br/><br/>This is a variable of its own so that an attachment that needs the id of a transit gateway of this<br/>call can be routed in the same run. | <pre>map(object({<br/>    transit_gateway_attachment_id = string<br/>    transit_gateway               = string<br/><br/>    route_table                  = optional(string)<br/>    propagate_to                 = optional(set(string), [])<br/>    replace_existing_association = optional(bool)<br/>  }))</pre> | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | Region to create everything in, which has to be the Region of the VPCs. Unset means the provider's region. | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the transit gateways, their route tables and the VPC attachments. Each one also gets a Name tag, which is its own name. | `map(string)` | `{}` | no |
| <a name="input_transit_gateways"></a> [transit\_gateways](#input\_transit\_gateways) | Transit gateways to create, keyed by name, which becomes the Name tag. None of the inputs is<br/>required, so {} is a transit gateway.<br/><br/>Secure defaults, each of which can be changed for a transit gateway:<br/>- default\_route\_table\_association = "disable" and default\_route\_table\_propagation = "disable", so an<br/>  attachment reaches nothing until it is given a route table. With "enable", the default of AWS,<br/>  every attachment is on one route table that learns every route.<br/>- auto\_accept\_shared\_attachments = "disable", so an attachment another account asks for waits until<br/>  it is in accepted\_vpc\_attachments.<br/><br/>ROUTE TABLES: route\_tables is a map of route tables, keyed by a name of your own, which becomes the<br/>Name tag. The outputs are keyed `<transit gateway>/<route table>`, so no name has a slash in it.<br/>vpc\_attachments, accepted\_vpc\_attachments and attachment\_routing say which attachments use a route<br/>table and which ones it learns routes from.<br/><br/>ROUTES: routes is a map of the static routes of a route table, keyed by a name of your own. Each one<br/>has one destination:<br/>- destination\_cidr\_block, an IPv4 or IPv6 range that is known at plan.<br/>- prefix\_list\_id, the id of a prefix list, by reference.<br/>And it goes to one of these:<br/>- attachment, a key of vpc\_attachments, accepted\_vpc\_attachments or attachment\_routing.<br/>- transit\_gateway\_attachment\_id, for an attachment that no other input names. One that is made from<br/>  the id of this transit gateway, such as a VPN connection's, goes in attachment\_routing, because<br/>  Terraform refuses the circle that it makes here.<br/>- blackhole = true, which drops the traffic.<br/><br/>The rest are the defaults of AWS: dns\_support = "enable", vpn\_ecmp\_support = "enable" and<br/>multicast\_support = "disable". Left to AWS unless given:<br/>- amazon\_side\_asn, the private ASN of the AWS side of a BGP session, which is 64512.<br/>- description.<br/>- encryption\_support, which encrypts the traffic between VPCs that enforce VPC Encryption Control. It<br/>  is off, and cannot be on together with security group referencing or multicast.<br/>- security\_group\_referencing\_support, which lets a security group rule name a group in another<br/>  attached VPC. It is off.<br/>- transit\_gateway\_cidr\_blocks, the addresses for Connect peers, private IP VPNs and Client VPN. Up to<br/>  five ranges, each a /24 or larger for IPv4 and a /64 or larger for IPv6.<br/><br/>Turning either default route table setting from "disable" to "enable", or changing multicast\_support,<br/>makes a new transit gateway. tags are added to the module's tags. timeouts sets the timeouts of the<br/>transit gateway; each key left unset uses the provider's default. | <pre>map(object({<br/>    description     = optional(string)<br/>    amazon_side_asn = optional(number)<br/><br/>    default_route_table_association = optional(string, "disable")<br/>    default_route_table_propagation = optional(string, "disable")<br/>    auto_accept_shared_attachments  = optional(string, "disable")<br/><br/>    dns_support                        = optional(string, "enable")<br/>    vpn_ecmp_support                   = optional(string, "enable")<br/>    multicast_support                  = optional(string, "disable")<br/>    encryption_support                 = optional(string)<br/>    security_group_referencing_support = optional(string)<br/>    transit_gateway_cidr_blocks        = optional(set(string))<br/><br/>    route_tables = optional(map(object({<br/>      routes = optional(map(object({<br/>        destination_cidr_block = optional(string)<br/>        prefix_list_id         = optional(string)<br/><br/>        attachment                    = optional(string)<br/>        transit_gateway_attachment_id = optional(string)<br/>        blackhole                     = optional(bool, false)<br/>      })), {})<br/><br/>      tags = optional(map(string), {})<br/>    })), {})<br/><br/>    tags = optional(map(string), {})<br/><br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_vpc_attachments"></a> [vpc\_attachments](#input\_vpc\_attachments) | VPC attachments to create, keyed by name, which becomes the Name tag. Each one takes vpc\_id, by<br/>reference, subnet\_ids and one transit gateway: transit\_gateway, a key of transit\_gateways, or<br/>transit\_gateway\_id for one made elsewhere, such as one that another account shares.<br/><br/>subnet\_ids has one subnet for each Availability Zone that is to reach the transit gateway. Nothing in<br/>a zone without one reaches it.<br/><br/>ROUTING, for an attachment with transit\_gateway:<br/>- route\_table is the key of the one route table that the attachment is associated with: where the<br/>  traffic that comes from the VPC is looked up.<br/>- propagate\_to is the keys of the route tables that learn the ranges of the VPC.<br/>An attachment with neither reaches nothing. For one with transit\_gateway\_id, the owner of the transit<br/>gateway does this.<br/><br/>VPC ROUTES: vpc\_routes is a map of the routes that the VPC sends to the transit gateway, keyed by a<br/>name of your own. Each one has route\_table\_id, by reference, and one destination:<br/>destination\_cidr\_block, destination\_ipv6\_cidr\_block or destination\_prefix\_list\_id. They are made once<br/>the VPC is attached, which AWS asks for, so they are here and not with the VPC.<br/><br/>The rest are the defaults of AWS: dns\_support = "enable", ipv6\_support = "disable" and<br/>appliance\_mode\_support = "disable". Set appliance\_mode\_support = "enable" for a VPC with a stateful<br/>firewall, so that both directions of a flow use one Availability Zone.<br/>security\_group\_referencing\_support is left to AWS, which turns it on, and works only when the transit<br/>gateway has it as well.<br/><br/>transit\_gateway\_default\_route\_table\_association and transit\_gateway\_default\_route\_table\_propagation<br/>put the attachment on the default route tables of the transit gateway. Unset follows the setting of a<br/>transit gateway of this call, except that an attachment with a route\_table is never associated with<br/>the default one. With transit\_gateway\_id, unset sends nothing, because neither can be set on a transit<br/>gateway of another account. When this account has made it elsewhere, set both to false to keep the<br/>attachment off the default route tables.<br/><br/>replace\_existing\_association = true takes the attachment off a route table it is already on. tags are<br/>added to the module's tags. timeouts in vpc\_routes sets the timeouts of a VPC route; each key left unset<br/>uses the provider's default. | <pre>map(object({<br/>    vpc_id     = string<br/>    subnet_ids = list(string)<br/><br/>    transit_gateway    = optional(string)<br/>    transit_gateway_id = optional(string)<br/><br/>    route_table                  = optional(string)<br/>    propagate_to                 = optional(set(string), [])<br/>    replace_existing_association = optional(bool, false)<br/><br/>    vpc_routes = optional(map(object({<br/>      route_table_id              = string<br/>      destination_cidr_block      = optional(string)<br/>      destination_ipv6_cidr_block = optional(string)<br/>      destination_prefix_list_id  = optional(string)<br/><br/>      timeouts = optional(object({<br/>        create = optional(string)<br/>        update = optional(string)<br/>        delete = optional(string)<br/>      }), {})<br/>    })), {})<br/><br/>    appliance_mode_support             = optional(string, "disable")<br/>    dns_support                        = optional(string, "enable")<br/>    ipv6_support                       = optional(string, "disable")<br/>    security_group_referencing_support = optional(string)<br/><br/>    transit_gateway_default_route_table_association = optional(bool)<br/>    transit_gateway_default_route_table_propagation = optional(bool)<br/><br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_accepted_vpc_attachments"></a> [accepted\_vpc\_attachments](#output\_accepted\_vpc\_attachments) | Map of attachment name to the full resource of each accepted VPC attachment. Sensitive, because it has the id of the account that owns the VPC. |
| <a name="output_arns"></a> [arns](#output\_arns) | Map of transit gateway name to ARN: what an AWS RAM share takes. |
| <a name="output_association_default_route_table_ids"></a> [association\_default\_route\_table\_ids](#output\_association\_default\_route\_table\_ids) | Map of transit gateway name to the id of the route table that new attachments are associated with by themselves. Empty unless a default route table setting is enable. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of transit gateway name to id: what a VPN connection takes as transit\_gateway\_id. |
| <a name="output_propagation_default_route_table_ids"></a> [propagation\_default\_route\_table\_ids](#output\_propagation\_default\_route\_table\_ids) | Map of transit gateway name to the id of the route table that learns the routes of new attachments by itself. Empty unless a default route table setting is enable. |
| <a name="output_route_table_ids"></a> [route\_table\_ids](#output\_route\_table\_ids) | Map of `<transit gateway>/<route table>` to id. |
| <a name="output_transit_gateways"></a> [transit\_gateways](#output\_transit\_gateways) | Map of transit gateway name to the full transit gateway resource. Sensitive, because it has the id of the account that owns the transit gateway. |
| <a name="output_vpc_attachment_ids"></a> [vpc\_attachment\_ids](#output\_vpc\_attachment\_ids) | Map of attachment name to id, for each of vpc\_attachments: what the owner of a shared transit gateway takes in accepted\_vpc\_attachments. |
| <a name="output_vpc_attachments"></a> [vpc\_attachments](#output\_vpc\_attachments) | Map of attachment name to the full VPC attachment resource. Sensitive, because it has the id of the account that owns the VPC. |
<!-- END_TF_DOCS -->
