policytest {
  targets = ["transit_gateway.policy.hcl"]
}

# What the module builds from a name only.
resource "aws_ec2_transit_gateway" "module_defaults" {
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "auto_accept_null" {
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = null
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

# On is the default of AWS for the association and the propagation.
resource "aws_ec2_transit_gateway" "association_on" {
  expect_failure = true
  attrs = {
    default_route_table_association = "enable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "association_null" {
  expect_failure = true
  attrs = {
    default_route_table_association = null
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "propagation_on" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "enable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "propagation_null" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = null
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "auto_accept_on" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "enable"
    tags                            = { Name = "tgw-ldo-euw2-prd-001" }
  }
}

resource "aws_ec2_transit_gateway" "no_tags" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = null
  }
}

resource "aws_ec2_transit_gateway" "no_name_among_the_tags" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Environment = "prd" }
  }
}

resource "aws_ec2_transit_gateway" "empty_name" {
  expect_failure = true
  attrs = {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"
    auto_accept_shared_attachments  = "disable"
    tags                            = { Name = "" }
  }
}
