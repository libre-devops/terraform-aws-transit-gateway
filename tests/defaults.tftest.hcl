# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {}

# Ids in the right format, for the calls that take everything by reference. The two default route table
# settings are true here, which is what the provider says of a transit gateway in another account.
mock_provider "aws" {
  alias = "by_reference"

  mock_resource "aws_vpc" {
    defaults = {
      id = "vpc-0123456789abcdef0"
    }
  }

  mock_resource "aws_subnet" {
    defaults = {
      id = "subnet-0123456789abcdef0"
    }
  }

  mock_resource "aws_route_table" {
    defaults = {
      id = "rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_managed_prefix_list" {
    defaults = {
      id = "pl-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpn_connection" {
    defaults = {
      transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1"
    }
  }

  mock_resource "aws_ec2_transit_gateway" {
    defaults = {
      id = "tgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id                                              = "tgw-attach-0123456789abcdef0"
      transit_gateway_default_route_table_association = true
      transit_gateway_default_route_table_propagation = true
    }
  }
}

variables {
  transit_gateways = {
    "tgw-ldo-euw2-tst-001" = {
      route_tables = { main = {} }
    }
  }

  vpc_attachments = {
    "tgwa-ldo-euw2-tst-app" = {
      transit_gateway = "tgw-ldo-euw2-tst-001"
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      route_table     = "main"
      propagate_to    = ["main"]
    }
  }
}

# What the module builds from the required inputs only.
run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].default_route_table_association == "disable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].default_route_table_propagation == "disable"
    error_message = "An attachment should join no default route table unless told otherwise."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].auto_accept_shared_attachments == "disable"
    error_message = "An attachment another account asks for should wait to be accepted."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].dns_support == "enable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].vpn_ecmp_support == "enable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].multicast_support == "disable"
    error_message = "DNS support, VPN ECMP support and multicast should be the defaults of AWS."
  }

  assert {
    condition = (
      aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].amazon_side_asn == null && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].description == null &&
      aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].security_group_referencing_support == null && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].transit_gateway_cidr_blocks == null
    )
    error_message = "The ASN, the description, security group referencing and the ranges should be left to AWS unless given."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].tags == tomap({ Name = "tgw-ldo-euw2-tst-001" }) && aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/main"].tags == tomap({ Name = "main" })
    error_message = "The keys should be the Name tags."
  }
}

run "attachment_defaults" {
  command = plan

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].vpc_id == "vpc-0123456789abcdef0" && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].subnet_ids == toset(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"])
    error_message = "The attachment should be in the VPC and the subnets it was given."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].appliance_mode_support == "disable" && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].dns_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].ipv6_support == "disable"
    error_message = "Appliance mode, DNS support and IPv6 support should be the defaults of AWS."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].transit_gateway_default_route_table_association == false && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].transit_gateway_default_route_table_propagation == false
    error_message = "The attachment should join no default route table."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].tags == tomap({ Name = "tgwa-ldo-euw2-tst-app" })
    error_message = "The key should be the Name tag."
  }

  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route_table_association.this)) == toset(["tgwa-ldo-euw2-tst-app"]) && toset(keys(aws_ec2_transit_gateway_route_table_propagation.this)) == toset(["tgwa-ldo-euw2-tst-app/main"])
    error_message = "The attachment should have one association, and one propagation for each route table in propagate_to."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-app"].replace_existing_association == false
    error_message = "An association should replace no other unless told to."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route.this) + length(aws_ec2_transit_gateway_prefix_list_reference.this) + length(aws_route.this) + length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) == 0
    error_message = "No route and no acceptance should be made without being asked for."
  }
}

# Applied with the mocked provider, where every id is different: each thing has to point at the right one.
run "hub_and_spoke" {
  command   = apply
  state_key = "hub_and_spoke"

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = {
          hub = {}
          workloads = {
            routes = {
              default   = { destination_cidr_block = "0.0.0.0/0", attachment = "tgwa-ldo-euw2-tst-hub" }
              workloads = { destination_cidr_block = "10.8.0.0/13", blackhole = true }
            }
          }
        }
      }
      "tgw-ldo-euw2-tst-002" = {
        route_tables = { hub = {} }
      }
    }
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-hub" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "hub"
        propagate_to    = ["workloads"]
      }
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef1"
        subnet_ids      = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
        route_table     = "workloads"
        propagate_to    = ["hub"]
      }
    }
  }

  assert {
    condition = (
      aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-hub"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-hub"].id &&
      aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-hub"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/hub"].id &&
      aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-app"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].id &&
      aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-app"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/workloads"].id
    )
    error_message = "Each attachment should be associated with its own route table, on its own transit gateway."
  }

  assert {
    condition = (
      toset(keys(aws_ec2_transit_gateway_route_table_propagation.this)) == toset(["tgwa-ldo-euw2-tst-hub/workloads", "tgwa-ldo-euw2-tst-app/hub"]) &&
      aws_ec2_transit_gateway_route_table_propagation.this["tgwa-ldo-euw2-tst-app/hub"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].id &&
      aws_ec2_transit_gateway_route_table_propagation.this["tgwa-ldo-euw2-tst-app/hub"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/hub"].id
    )
    error_message = "Each attachment should propagate to the route tables it was given, and to no others."
  }

  assert {
    condition = (
      aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/workloads/default"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-hub"].id &&
      aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/workloads/default"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/workloads"].id &&
      aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/workloads/default"].blackhole == false
    )
    error_message = "A route should go to the attachment it names."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/workloads/workloads"].blackhole == true && aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/workloads/workloads"].transit_gateway_attachment_id == null
    error_message = "A blackhole route should have no attachment."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-hub"].transit_gateway_id == aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].id && aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-002/hub"].transit_gateway_id == aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-002"].id
    error_message = "An attachment and a route table should be on the transit gateway they were given."
  }

  assert {
    condition     = output.ids == { for name, gateway in aws_ec2_transit_gateway.this : name => gateway.id } && toset(keys(output.route_table_ids)) == toset(["tgw-ldo-euw2-tst-001/hub", "tgw-ldo-euw2-tst-001/workloads", "tgw-ldo-euw2-tst-002/hub"]) && toset(keys(output.vpc_attachment_ids)) == toset(["tgwa-ldo-euw2-tst-hub", "tgwa-ldo-euw2-tst-app"])
    error_message = "The outputs should be keyed by transit gateway, by route table and by attachment."
  }
}

run "transit_gateway_settings_pass_through" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        description                        = "Network hub"
        amazon_side_asn                    = 4200000000
        dns_support                        = "disable"
        vpn_ecmp_support                   = "disable"
        multicast_support                  = "enable"
        security_group_referencing_support = "enable"
        transit_gateway_cidr_blocks        = ["10.255.0.0/24", "2001:db8:ffff::/64"]
        timeouts                           = { create = "20m", update = "21m", delete = "22m" }
        route_tables                       = { main = {} }
      }
      "tgw-ldo-euw2-tst-002" = {
        encryption_support = "enable"
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].description == "Network hub" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].amazon_side_asn == 4200000000
    error_message = "The description and the ASN should pass through."
  }

  assert {
    condition = (
      aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].dns_support == "disable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].vpn_ecmp_support == "disable" &&
      aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].multicast_support == "enable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].security_group_referencing_support == "enable" &&
      aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-002"].encryption_support == "enable"
    )
    error_message = "Each setting should pass through."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].transit_gateway_cidr_blocks == toset(["10.255.0.0/24", "2001:db8:ffff::/64"])
    error_message = "The ranges should pass through."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].timeouts.create == "20m" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].timeouts.update == "21m" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].timeouts.delete == "22m"
    error_message = "The timeouts should pass through."
  }
}

run "attachment_settings_pass_through" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway                    = "tgw-ldo-euw2-tst-001"
        vpc_id                             = "vpc-0123456789abcdef0"
        subnet_ids                         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table                        = "main"
        replace_existing_association       = true
        appliance_mode_support             = "enable"
        dns_support                        = "disable"
        ipv6_support                       = "enable"
        security_group_referencing_support = "disable"
      }
    }
  }

  assert {
    condition = (
      aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].appliance_mode_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].dns_support == "disable" &&
      aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].ipv6_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].security_group_referencing_support == "disable"
    )
    error_message = "Each setting should pass through."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-app"].replace_existing_association == true && length(aws_ec2_transit_gateway_route_table_propagation.this) == 0
    error_message = "replace_existing_association should pass through, and nothing should learn the routes of an attachment without propagate_to."
  }
}

run "region_and_tags_pass_through" {
  command = plan

  variables {
    region = "eu-west-1"
    tags   = { Environment = "tst", Owner = "platform" }
    transit_gateways = {
      "tgw-ldo-euw1-tst-001" = {
        tags = { Owner = "network" }
        route_tables = {
          main = {
            tags = { Purpose = "workloads" }
            routes = {
              internal = { destination_cidr_block = "10.0.0.0/8", blackhole = true }
              partner  = { prefix_list_id = "pl-0123456789abcdef0", blackhole = true }
            }
          }
        }
      }
    }
    vpc_attachments = {
      "tgwa-ldo-euw1-tst-app" = {
        transit_gateway = "tgw-ldo-euw1-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        propagate_to    = ["main"]
        vpc_routes      = { internal = { route_table_id = "rtb-0123456789abcdef0", destination_cidr_block = "10.0.0.0/8" } }
        tags            = { Owner = "app" }
      }
    }
    accepted_vpc_attachments = {
      "tgwa-ldo-euw1-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", tags = { Owner = "partner" } }
    }
  }

  assert {
    condition = alltrue([
      for region in concat(
        values(aws_ec2_transit_gateway.this)[*].region, values(aws_ec2_transit_gateway_route_table.this)[*].region, values(aws_ec2_transit_gateway_route.this)[*].region,
        values(aws_ec2_transit_gateway_prefix_list_reference.this)[*].region, values(aws_ec2_transit_gateway_vpc_attachment.this)[*].region, values(aws_ec2_transit_gateway_vpc_attachment_accepter.this)[*].region,
        values(aws_ec2_transit_gateway_route_table_association.this)[*].region, values(aws_ec2_transit_gateway_route_table_propagation.this)[*].region, values(aws_route.this)[*].region,
      ) : region == "eu-west-1"
    ])
    error_message = "Everything should be in the region that was given."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw1-tst-001"].tags == tomap({ Environment = "tst", Name = "tgw-ldo-euw1-tst-001", Owner = "network" }) && aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw1-tst-001/main"].tags == tomap({ Environment = "tst", Name = "main", Owner = "platform", Purpose = "workloads" })
    error_message = "The module's tags, the Name tag and the own tags of a transit gateway or a route table should be merged, its own winning."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw1-tst-app"].tags == tomap({ Environment = "tst", Name = "tgwa-ldo-euw1-tst-app", Owner = "app" }) && aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw1-tst-shared"].tags == tomap({ Environment = "tst", Name = "tgwa-ldo-euw1-tst-shared", Owner = "partner" })
    error_message = "The module's tags, the Name tag and the own tags of an attachment should be merged, its own winning."
  }
}

run "warns_when_the_default_route_table_is_on" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        default_route_table_association = "enable"
        default_route_table_propagation = "enable"
        route_tables                    = { main = {} }
      }
    }
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-default" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
      "tgwa-ldo-euw2-tst-main" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef1"
        subnet_ids      = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
        route_table     = "main"
      }
      "tgwa-ldo-euw2-tst-neither" = {
        transit_gateway                                 = "tgw-ldo-euw2-tst-001"
        vpc_id                                          = "vpc-0123456789abcdef2"
        subnet_ids                                      = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"]
        transit_gateway_default_route_table_association = false
        transit_gateway_default_route_table_propagation = false
      }
    }
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001" }
    }
    attachment_routing = {
      vpn = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].default_route_table_association == "enable" && aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].default_route_table_propagation == "enable"
    error_message = "Both settings should pass through."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-default"].transit_gateway_default_route_table_association == true && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-default"].transit_gateway_default_route_table_propagation == true
    error_message = "An attachment should follow the settings of its transit gateway."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-main"].transit_gateway_default_route_table_association == false && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-main"].transit_gateway_default_route_table_propagation == true
    error_message = "An attachment with a route table should not be associated with the default one as well."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-neither"].transit_gateway_default_route_table_association == false && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-neither"].transit_gateway_default_route_table_propagation == false
    error_message = "An attachment should stay off the default route tables when told to."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw2-tst-shared"].transit_gateway_default_route_table_association == true && aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw2-tst-shared"].transit_gateway_default_route_table_propagation == true
    error_message = "An accepted attachment should follow the settings of its transit gateway."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["vpn"].replace_existing_association == true
    error_message = "An attachment made elsewhere should be taken off the default route table that AWS has put it on."
  }

  expect_failures = [check.default_route_table_is_off]
}

run "warns_when_only_propagation_is_on" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        default_route_table_propagation = "enable"
        route_tables                    = { main = {} }
      }
    }
  }

  expect_failures = [check.default_route_table_is_off]
}

run "warns_when_shared_attachments_are_accepted_automatically" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        auto_accept_shared_attachments = "enable"
        route_tables                   = { main = {} }
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].auto_accept_shared_attachments == "enable"
    error_message = "The setting should pass through."
  }

  expect_failures = [check.shared_attachments_are_accepted_by_hand]
}

run "warns_when_an_attachment_has_one_subnet" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0"]
        route_table     = "main"
      }
    }
  }

  expect_failures = [check.attachments_span_two_subnets]
}

# One of each kind, so the check sees every shape.
run "warns_when_an_attachment_has_no_route_table" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        propagate_to    = ["main"]
      }
      "tgwa-ldo-euw2-tst-elsewhere" = {
        transit_gateway_id = "tgw-0123456789abcdef0"
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
    }
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
    attachment_routing = {
      vpn = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route_table_association.this)) == toset(["tgwa-ldo-euw2-tst-shared", "vpn"])
    error_message = "An attachment without a route table should have no association."
  }

  expect_failures = [check.attachments_have_a_route_table]
}

run "warns_when_an_attachment_made_elsewhere_has_no_route_table" {
  command = plan

  variables {
    attachment_routing = {
      vpn = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1", transit_gateway = "tgw-ldo-euw2-tst-001" }
    }
  }

  expect_failures = [check.attachments_have_a_route_table]
}

# Its owner routes it, so there is nothing to warn about here.
run "no_warning_for_a_transit_gateway_made_elsewhere" {
  command = plan

  variables {
    transit_gateways = {}
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway_id = "tgw-0123456789abcdef0"
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
      "tgwa-ldo-euw2-tst-own" = {
        transit_gateway_id                              = "tgw-0123456789abcdef1"
        vpc_id                                          = "vpc-0123456789abcdef0"
        subnet_ids                                      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        transit_gateway_default_route_table_association = false
        transit_gateway_default_route_table_propagation = false
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].transit_gateway_id == "tgw-0123456789abcdef0"
    error_message = "The attachment should be on the transit gateway it was given."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-own"].transit_gateway_default_route_table_association == false && aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-own"].transit_gateway_default_route_table_propagation == false
    error_message = "An attachment should stay off the default route tables of a transit gateway made elsewhere when told to."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this) + length(aws_ec2_transit_gateway_route_table_association.this) + length(aws_ec2_transit_gateway_route_table_propagation.this) == 0
    error_message = "Only the attachment should be made."
  }
}

run "accepted_attachments" {
  command   = apply
  state_key = "accepted_attachments"

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = {
        transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0"
        transit_gateway               = "tgw-ldo-euw2-tst-001"
        route_table                   = "main"
        propagate_to                  = ["main"]
      }
      "tgwa-ldo-euw2-tst-elsewhere" = {
        transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1"
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw2-tst-shared"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0"
    error_message = "The attachment that was named should be accepted."
  }

  assert {
    condition     = alltrue([for attachment in values(aws_ec2_transit_gateway_vpc_attachment_accepter.this) : attachment.transit_gateway_default_route_table_association == false && attachment.transit_gateway_default_route_table_propagation == false])
    error_message = "An accepted attachment should join no default route table."
  }

  # The id of the acceptance, so that the route table waits for it.
  assert {
    condition = (
      aws_ec2_transit_gateway_route_table_association.this["tgwa-ldo-euw2-tst-shared"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw2-tst-shared"].id &&
      aws_ec2_transit_gateway_route_table_propagation.this["tgwa-ldo-euw2-tst-shared/main"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment_accepter.this["tgwa-ldo-euw2-tst-shared"].id
    )
    error_message = "An accepted attachment should be routed once it is accepted."
  }

  assert {
    condition     = !contains(keys(aws_ec2_transit_gateway_route_table_association.this), "tgwa-ldo-euw2-tst-elsewhere")
    error_message = "An attachment without a route table should have no association."
  }
}

run "attachments_made_elsewhere_are_routed" {
  command   = apply
  state_key = "attachments_made_elsewhere_are_routed"

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = {
          main = {
            routes = {
              office = { destination_cidr_block = "192.168.0.0/16", attachment = "peering" }
              ipv6   = { destination_cidr_block = "2001:db8::/32", transit_gateway_attachment_id = "tgw-attach-0123456789abcdef3" }
            }
          }
        }
      }
    }
    attachment_routing = {
      vpn = {
        transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1"
        transit_gateway               = "tgw-ldo-euw2-tst-001"
        route_table                   = "main"
        propagate_to                  = ["main"]
      }
      peering = {
        transit_gateway_attachment_id = "tgw-attach-0123456789abcdef2"
        transit_gateway               = "tgw-ldo-euw2-tst-001"
        route_table                   = "main"
        replace_existing_association  = true
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["vpn"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef1" && aws_ec2_transit_gateway_route_table_association.this["vpn"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/main"].id && aws_ec2_transit_gateway_route_table_propagation.this["vpn/main"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef1"
    error_message = "The VPN should be associated with its route table and propagate to it."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["vpn"].replace_existing_association == false && aws_ec2_transit_gateway_route_table_association.this["peering"].replace_existing_association == true
    error_message = "An association should replace another only on a transit gateway with a default route table, or when told to."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/main/office"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef2" && aws_ec2_transit_gateway_route.this["tgw-ldo-euw2-tst-001/main/ipv6"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef3"
    error_message = "A route should go to an attachment in attachment_routing by its key, or to any other by its id."
  }
}

run "prefix_list_routes" {
  command   = apply
  state_key = "prefix_list_routes"

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = {
          main = {
            routes = {
              app     = { prefix_list_id = "pl-0123456789abcdef0", attachment = "tgwa-ldo-euw2-tst-app" }
              other   = { prefix_list_id = "pl-0123456789abcdef1", transit_gateway_attachment_id = "tgw-attach-0123456789abcdef3" }
              dropped = { prefix_list_id = "pl-0123456789abcdef2", blackhole = true }
            }
          }
        }
      }
    }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route.this) == 0 && length(aws_ec2_transit_gateway_prefix_list_reference.this) == 3
    error_message = "A route to a prefix list should be a prefix list reference."
  }

  assert {
    condition = (
      aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/app"].prefix_list_id == "pl-0123456789abcdef0" &&
      aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/app"].transit_gateway_attachment_id == aws_ec2_transit_gateway_vpc_attachment.this["tgwa-ldo-euw2-tst-app"].id &&
      aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/app"].transit_gateway_route_table_id == aws_ec2_transit_gateway_route_table.this["tgw-ldo-euw2-tst-001/main"].id &&
      aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/other"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef3"
    )
    error_message = "A prefix list reference should go to the attachment it names."
  }

  assert {
    condition     = aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/dropped"].blackhole == true && aws_ec2_transit_gateway_prefix_list_reference.this["tgw-ldo-euw2-tst-001/main/dropped"].transit_gateway_attachment_id == null
    error_message = "A blackhole prefix list reference should have no attachment."
  }
}

run "vpc_routes" {
  command   = apply
  state_key = "vpc_routes"

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes = {
          internal = { route_table_id = "rtb-0123456789abcdef0", destination_cidr_block = "10.0.0.0/8", timeouts = { create = "10m", update = "11m", delete = "12m" } }
          ipv6     = { route_table_id = "rtb-0123456789abcdef0", destination_ipv6_cidr_block = "2001:db8::/32" }
          partner  = { route_table_id = "rtb-0123456789abcdef1", destination_prefix_list_id = "pl-0123456789abcdef0" }
        }
      }
    }
  }

  assert {
    condition     = alltrue([for route in values(aws_route.this) : route.transit_gateway_id == aws_ec2_transit_gateway.this["tgw-ldo-euw2-tst-001"].id]) && length(aws_route.this) == 3
    error_message = "Every VPC route should go to the transit gateway of the attachment."
  }

  assert {
    condition = (
      aws_route.this["tgwa-ldo-euw2-tst-app/internal"].route_table_id == "rtb-0123456789abcdef0" && aws_route.this["tgwa-ldo-euw2-tst-app/internal"].destination_cidr_block == "10.0.0.0/8" &&
      aws_route.this["tgwa-ldo-euw2-tst-app/ipv6"].destination_ipv6_cidr_block == "2001:db8::/32" &&
      aws_route.this["tgwa-ldo-euw2-tst-app/partner"].route_table_id == "rtb-0123456789abcdef1" && aws_route.this["tgwa-ldo-euw2-tst-app/partner"].destination_prefix_list_id == "pl-0123456789abcdef0"
    )
    error_message = "Each VPC route should have its own route table and destination."
  }

  assert {
    condition     = aws_route.this["tgwa-ldo-euw2-tst-app/internal"].timeouts.create == "10m" && aws_route.this["tgwa-ldo-euw2-tst-app/internal"].timeouts.update == "11m" && aws_route.this["tgwa-ldo-euw2-tst-app/internal"].timeouts.delete == "12m"
    error_message = "The timeouts of a VPC route should pass through."
  }
}

# Applied with the mocked provider: none of the references is known when the plan is made, and the VPN
# connection needs the transit gateway that routes it.
run "references_known_only_after_apply" {
  command = apply

  providers = {
    aws = aws.by_reference
  }

  module {
    source = "./tests/by_reference"
  }

  assert {
    condition     = output.ids["tgw-ldo-euw2-tst-001"] == "tgw-0123456789abcdef0" && output.vpc_attachments["tgwa-ldo-euw2-tst-app"].vpc_id == output.vpc_ids["app"]
    error_message = "An attachment should take a VPC made in the same run."
  }

  assert {
    condition     = output.accepted_vpc_attachments["tgwa-ldo-euw2-tst-shared"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0"
    error_message = "An attachment asked for in the same run should be accepted."
  }

  # The mocked provider fills in true only where the module sends nothing.
  assert {
    condition     = output.shared_vpc_attachments["tgwa-ldo-euw2-tst-shared"].transit_gateway_default_route_table_association == true && output.shared_vpc_attachments["tgwa-ldo-euw2-tst-shared"].transit_gateway_default_route_table_propagation == true
    error_message = "Neither default route table setting should be sent for a transit gateway made elsewhere."
  }

  assert {
    condition     = output.vpc_attachments["tgwa-ldo-euw2-tst-app"].transit_gateway_default_route_table_association == false && output.vpc_attachments["tgwa-ldo-euw2-tst-app"].transit_gateway_default_route_table_propagation == false
    error_message = "Both default route table settings should be sent for a transit gateway of the same call."
  }
}

run "warns_when_there_is_nothing_to_make" {
  command = plan

  variables {
    transit_gateways = {}
    vpc_attachments  = {}
  }

  expect_failures = [check.has_transit_gateways_or_attachments]
}

run "refuses_a_route_table_with_a_slash" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = {}, "eu/main" = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_an_unknown_setting" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        default_route_table_association = "off"
        route_tables                    = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_an_unknown_encryption_setting" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        encryption_support = "on"
        route_tables       = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_an_asn_that_is_not_private" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        amazon_side_asn = 65535
        route_tables    = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_an_asn_that_is_not_whole" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        amazon_side_asn = 64512.5
        route_tables    = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_encryption_with_security_group_referencing" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        encryption_support                 = "enable"
        security_group_referencing_support = "enable"
        route_tables                       = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_encryption_with_multicast" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        encryption_support = "enable"
        multicast_support  = "enable"
        route_tables       = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_transit_gateway_range_that_is_too_small" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        transit_gateway_cidr_blocks = ["10.255.0.0/25"]
        route_tables                = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_an_ipv6_transit_gateway_range_that_is_too_small" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        transit_gateway_cidr_blocks = ["2001:db8::/65"]
        route_tables                = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_link_local_transit_gateway_range" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        transit_gateway_cidr_blocks = ["169.254.0.0/24"]
        route_tables                = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_six_transit_gateway_ranges" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        transit_gateway_cidr_blocks = ["10.1.0.0/24", "10.2.0.0/24", "10.3.0.0/24", "10.4.0.0/24", "10.5.0.0/24", "10.6.0.0/24"]
        route_tables                = { main = {} }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_route_without_a_destination" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_route_with_two_destinations" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", prefix_list_id = "pl-0123456789abcdef0", blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_route_without_a_target" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8" } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_blackhole_route_with_an_attachment" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", attachment = "tgwa-ldo-euw2-tst-app", blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_route_with_two_attachments" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", attachment = "tgwa-ldo-euw2-tst-app", transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0" } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_malformed_destination" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0", blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_malformed_prefix_list_id" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { prefix_list_id = "partner", blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_malformed_attachment_id_in_a_route" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", transit_gateway_attachment_id = "tgwa-ldo-euw2-tst-app" } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_two_routes_to_one_destination" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", attachment = "tgwa-ldo-euw2-tst-app" }, dropped = { destination_cidr_block = "10.0.0.0/8", blackhole = true } } } }
      }
    }
  }

  expect_failures = [var.transit_gateways]
}

run "refuses_a_route_to_an_unknown_attachment" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", attachment = "tgwa-ldo-euw2-tst-other" } } } }
      }
    }
  }

  expect_failures = [aws_ec2_transit_gateway_route.this]
}

run "refuses_a_prefix_list_route_to_an_unknown_attachment" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = {
        route_tables = { main = { routes = { app = { prefix_list_id = "pl-0123456789abcdef0", attachment = "tgwa-ldo-euw2-tst-other" } } } }
      }
    }
  }

  expect_failures = [aws_ec2_transit_gateway_prefix_list_reference.this]
}

run "refuses_a_route_to_an_attachment_of_another_transit_gateway" {
  command = plan

  variables {
    transit_gateways = {
      "tgw-ldo-euw2-tst-001" = { route_tables = { main = {} } }
      "tgw-ldo-euw2-tst-002" = { route_tables = { main = { routes = { app = { destination_cidr_block = "10.0.0.0/8", attachment = "tgwa-ldo-euw2-tst-app" } } } } }
    }
  }

  expect_failures = [aws_ec2_transit_gateway_route.this]
}

run "refuses_an_attachment_with_a_slash" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa/app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_attachment_without_a_transit_gateway" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        vpc_id     = "vpc-0123456789abcdef0"
        subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_attachment_with_two_transit_gateways" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway    = "tgw-ldo-euw2-tst-001"
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table        = "main"
        transit_gateway_id = "tgw-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_unknown_transit_gateway" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-002"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_malformed_transit_gateway_id" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        transit_gateway_id = "tgw-ldo-euw2-tst-001"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_malformed_vpc_id" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-ldo-euw2-tst-001"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_attachment_without_a_subnet" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = []
        route_table     = "main"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_malformed_subnet_id" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "private-a"]
        route_table     = "main"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_unknown_route_table" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "hub"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_unknown_route_table_in_propagate_to" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        propagate_to    = ["main", "hub"]
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_route_table_for_a_transit_gateway_made_elsewhere" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table        = "main"
        transit_gateway_id = "tgw-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_route_table_beside_the_default_one" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway                                 = "tgw-ldo-euw2-tst-001"
        vpc_id                                          = "vpc-0123456789abcdef0"
        subnet_ids                                      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table                                     = "main"
        transit_gateway_default_route_table_association = true
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_unknown_attachment_setting" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway        = "tgw-ldo-euw2-tst-001"
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table            = "main"
        appliance_mode_support = "true"
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_vpc_route_without_a_destination" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "rtb-0123456789abcdef0" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_vpc_route_with_two_destinations" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "rtb-0123456789abcdef0", destination_cidr_block = "10.0.0.0/8", destination_prefix_list_id = "pl-0123456789abcdef0" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_malformed_vpc_route_table_id" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "private", destination_cidr_block = "10.0.0.0/8" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_ipv6_range_as_an_ipv4_destination" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "rtb-0123456789abcdef0", destination_cidr_block = "2001:db8::/32" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_ipv4_range_as_an_ipv6_destination" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "rtb-0123456789abcdef0", destination_ipv6_cidr_block = "10.0.0.0/8" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_a_malformed_prefix_list_id_in_a_vpc_route" {
  command = plan

  variables {
    vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = {
        transit_gateway = "tgw-ldo-euw2-tst-001"
        vpc_id          = "vpc-0123456789abcdef0"
        subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        route_table     = "main"
        vpc_routes      = { hub = { route_table_id = "rtb-0123456789abcdef0", destination_prefix_list_id = "partner" } }
      }
    }
  }

  expect_failures = [var.vpc_attachments]
}

run "refuses_an_accepted_attachment_with_a_slash" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa/shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_an_accepted_attachment_with_a_name_in_use" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-app" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_a_malformed_accepted_attachment_id" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_an_accepted_attachment_on_an_unknown_transit_gateway" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-002" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_an_accepted_attachment_with_an_unknown_route_table" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "hub" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_an_accepted_attachment_with_a_route_table_and_no_transit_gateway" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", route_table = "main" }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_an_accepted_attachment_with_a_route_table_beside_the_default_one" {
  command = plan

  variables {
    accepted_vpc_attachments = {
      "tgwa-ldo-euw2-tst-shared" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main", transit_gateway_default_route_table_association = true }
    }
  }

  expect_failures = [var.accepted_vpc_attachments]
}

run "refuses_attachment_routing_with_a_slash" {
  command = plan

  variables {
    attachment_routing = {
      "vpn/office" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.attachment_routing]
}

run "refuses_attachment_routing_with_a_name_in_use" {
  command = plan

  variables {
    attachment_routing = {
      "tgwa-ldo-euw2-tst-app" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.attachment_routing]
}

run "refuses_attachment_routing_with_a_malformed_id" {
  command = plan

  variables {
    attachment_routing = {
      "vpn" = { transit_gateway_attachment_id = "vpn-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main" }
    }
  }

  expect_failures = [var.attachment_routing]
}

run "refuses_attachment_routing_on_an_unknown_transit_gateway" {
  command = plan

  variables {
    attachment_routing = {
      "vpn" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-002" }
    }
  }

  expect_failures = [var.attachment_routing]
}

run "refuses_attachment_routing_with_an_unknown_route_table" {
  command = plan

  variables {
    attachment_routing = {
      "vpn" = { transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0", transit_gateway = "tgw-ldo-euw2-tst-001", route_table = "main", propagate_to = ["hub"] }
    }
  }

  expect_failures = [var.attachment_routing]
}
