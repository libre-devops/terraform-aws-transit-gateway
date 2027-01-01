# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one transit gateway or attachment.
check "has_transit_gateways_or_attachments" {
  assert {
    condition     = length(var.transit_gateways) + length(var.vpc_attachments) + length(var.accepted_vpc_attachments) > 0
    error_message = "No transit_gateways, vpc_attachments or accepted_vpc_attachments were supplied, so this module creates nothing."
  }
}

# On the default route table every attachment reaches every other one.
check "default_route_table_is_off" {
  assert {
    condition     = alltrue([for gateway in values(var.transit_gateways) : gateway.default_route_table_association != "enable" && gateway.default_route_table_propagation != "enable"])
    error_message = "A transit gateway has default_route_table_association or default_route_table_propagation set to \"enable\", so a new attachment joins the default route table by itself. With both, every attachment reaches every other one. Leave them on \"disable\" and give each attachment a route_table and propagate_to."
  }
}

check "attachments_span_two_subnets" {
  assert {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : length(attachment.subnet_ids) != 1])
    error_message = "A VPC attachment has one subnet only, so nothing in the other Availability Zones of the VPC reaches the transit gateway, and the attachment goes when its zone does. Add a subnet in a second zone: an attachment costs the same with two."
  }
}

# Without a route table the traffic that comes from an attachment is dropped.
check "attachments_have_a_route_table" {
  assert {
    condition = alltrue([
      for attachment in concat(
        [for attachment in values(var.vpc_attachments) : { transit_gateway = attachment.transit_gateway, route_table = attachment.route_table, default = attachment.transit_gateway_default_route_table_association }],
        [for attachment in values(var.accepted_vpc_attachments) : { transit_gateway = attachment.transit_gateway, route_table = attachment.route_table, default = attachment.transit_gateway_default_route_table_association }],
        [for attachment in values(var.attachment_routing) : { transit_gateway = attachment.transit_gateway, route_table = attachment.route_table, default = null }],
      ) : attachment.transit_gateway == null || attachment.route_table != null || attachment.default == true || try(var.transit_gateways[attachment.transit_gateway].default_route_table_association == "enable", true)
    ])
    error_message = "An attachment has no route_table, and its transit gateway has no default one, so it can send nothing. Set route_table to a key of the route_tables of its transit gateway."
  }
}

check "shared_attachments_are_accepted_by_hand" {
  assert {
    condition     = alltrue([for gateway in values(var.transit_gateways) : gateway.auto_accept_shared_attachments != "enable"])
    error_message = "A transit gateway has auto_accept_shared_attachments = \"enable\", so any account it is shared with can attach a VPC without anybody here agreeing to it. Leave it on \"disable\" and list each attachment in accepted_vpc_attachments."
  }
}
