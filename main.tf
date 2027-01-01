# Transit gateways keyed by name, with their route tables, VPC attachments and routes. A transit gateway
# made from nothing but its name has no default route table, so an attachment reaches only what its route
# table says. Each default can be changed for a transit gateway.

locals {
  # Everything inside a transit gateway, keyed "<transit gateway>/<name>", with the names it was found by.
  route_tables = merge([
    for gateway_name, gateway in var.transit_gateways : {
      for name, table in gateway.route_tables : "${gateway_name}/${name}" => merge(table, { transit_gateway = gateway_name, name = name })
    }
  ]...)

  routes = merge([
    for key, table in local.route_tables : {
      for name, route in table.routes : "${key}/${name}" => merge(route, { route_table = key, transit_gateway = table.transit_gateway })
    }
  ]...)

  # Every attachment this call can route, in one shape. Only the keys and the names a caller writes decide
  # what is made, so an id can wait for apply.
  attachments = merge(
    {
      for name, attachment in var.vpc_attachments : name => {
        id                           = aws_ec2_transit_gateway_vpc_attachment.this[name].id
        transit_gateway              = attachment.transit_gateway
        route_table                  = attachment.route_table
        propagate_to                 = attachment.propagate_to
        replace_existing_association = attachment.replace_existing_association
      }
    },
    {
      for name, attachment in var.accepted_vpc_attachments : name => {
        id                           = aws_ec2_transit_gateway_vpc_attachment_accepter.this[name].id
        transit_gateway              = attachment.transit_gateway
        route_table                  = attachment.route_table
        propagate_to                 = attachment.propagate_to
        replace_existing_association = attachment.replace_existing_association
      }
    },
    {
      for name, attachment in var.attachment_routing : name => {
        id              = attachment.transit_gateway_attachment_id
        transit_gateway = attachment.transit_gateway
        route_table     = attachment.route_table
        propagate_to    = attachment.propagate_to

        # AWS has put the attachment on the default route table by now, and one is all it can be on.
        replace_existing_association = (
          attachment.replace_existing_association != null ? attachment.replace_existing_association :
          var.transit_gateways[attachment.transit_gateway].default_route_table_association == "enable"
        )
      }
    },
  )

  propagations = merge([
    for name, attachment in local.attachments : {
      for table in attachment.propagate_to : "${name}/${table}" => { attachment = name, route_table = "${attachment.transit_gateway}/${table}" }
    }
  ]...)

  vpc_routes = merge([
    for name, attachment in var.vpc_attachments : {
      for route_name, route in attachment.vpc_routes : "${name}/${route_name}" => merge(route, { attachment = name })
    }
  ]...)
}

resource "aws_ec2_transit_gateway" "this" {
  for_each = var.transit_gateways

  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  description     = each.value.description
  amazon_side_asn = each.value.amazon_side_asn

  default_route_table_association = each.value.default_route_table_association
  default_route_table_propagation = each.value.default_route_table_propagation
  auto_accept_shared_attachments  = each.value.auto_accept_shared_attachments

  dns_support                        = each.value.dns_support
  vpn_ecmp_support                   = each.value.vpn_ecmp_support
  multicast_support                  = each.value.multicast_support
  encryption_support                 = each.value.encryption_support
  security_group_referencing_support = each.value.security_group_referencing_support
  transit_gateway_cidr_blocks        = each.value.transit_gateway_cidr_blocks

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  for_each = var.vpc_attachments

  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  transit_gateway_id = each.value.transit_gateway != null ? aws_ec2_transit_gateway.this[each.value.transit_gateway].id : each.value.transit_gateway_id
  vpc_id             = each.value.vpc_id
  subnet_ids         = each.value.subnet_ids

  appliance_mode_support             = each.value.appliance_mode_support
  dns_support                        = each.value.dns_support
  ipv6_support                       = each.value.ipv6_support
  security_group_referencing_support = each.value.security_group_referencing_support

  # Null for a transit gateway made elsewhere: another account's default route tables cannot be changed from
  # here, and the provider would try to at every apply.
  transit_gateway_default_route_table_association = (
    each.value.transit_gateway_default_route_table_association != null ? each.value.transit_gateway_default_route_table_association :
    each.value.transit_gateway == null ? null :
    var.transit_gateways[each.value.transit_gateway].default_route_table_association == "enable" && each.value.route_table == null
  )
  transit_gateway_default_route_table_propagation = (
    each.value.transit_gateway_default_route_table_propagation != null ? each.value.transit_gateway_default_route_table_propagation :
    each.value.transit_gateway == null ? null :
    var.transit_gateways[each.value.transit_gateway].default_route_table_propagation == "enable"
  )
}

# The provider's own default is to join the default route tables, so false is written out.
resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "this" {
  for_each = var.accepted_vpc_attachments

  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  transit_gateway_attachment_id = each.value.transit_gateway_attachment_id

  transit_gateway_default_route_table_association = (
    each.value.transit_gateway_default_route_table_association != null ? each.value.transit_gateway_default_route_table_association :
    each.value.transit_gateway == null ? false :
    var.transit_gateways[each.value.transit_gateway].default_route_table_association == "enable" && each.value.route_table == null
  )
  transit_gateway_default_route_table_propagation = (
    each.value.transit_gateway_default_route_table_propagation != null ? each.value.transit_gateway_default_route_table_propagation :
    each.value.transit_gateway == null ? false :
    var.transit_gateways[each.value.transit_gateway].default_route_table_propagation == "enable"
  )
}

resource "aws_ec2_transit_gateway_route_table" "this" {
  for_each = local.route_tables

  region = var.region
  tags   = merge(var.tags, { Name = each.value.name }, each.value.tags)

  transit_gateway_id = aws_ec2_transit_gateway.this[each.value.transit_gateway].id
}

# Where the traffic that comes from an attachment is looked up.
resource "aws_ec2_transit_gateway_route_table_association" "this" {
  for_each = { for name, attachment in local.attachments : name => attachment if attachment.route_table != null }

  region = var.region

  transit_gateway_attachment_id  = each.value.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this["${each.value.transit_gateway}/${each.value.route_table}"].id
  replace_existing_association   = each.value.replace_existing_association
}

# Which route tables learn the way to an attachment.
resource "aws_ec2_transit_gateway_route_table_propagation" "this" {
  for_each = local.propagations

  region = var.region

  transit_gateway_attachment_id  = local.attachments[each.value.attachment].id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
}

# The attachment is checked here and not in the variable, which would then wait for attachment_routing and
# so for whatever is made from the id of a transit gateway of this call.
resource "aws_ec2_transit_gateway_route" "this" {
  for_each = { for key, route in local.routes : key => route if route.destination_cidr_block != null }

  region = var.region

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  destination_cidr_block         = each.value.destination_cidr_block
  transit_gateway_attachment_id  = each.value.attachment != null ? local.attachments[each.value.attachment].id : each.value.transit_gateway_attachment_id
  blackhole                      = each.value.blackhole

  lifecycle {
    precondition {
      condition     = each.value.attachment == null ? true : try(local.attachments[each.value.attachment].transit_gateway == each.value.transit_gateway, false)
      error_message = "The attachment of a route must be a key of vpc_attachments, accepted_vpc_attachments or attachment_routing, and be on the same transit gateway as the route table."
    }
  }
}

resource "aws_ec2_transit_gateway_prefix_list_reference" "this" {
  for_each = { for key, route in local.routes : key => route if route.destination_cidr_block == null }

  region = var.region

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  prefix_list_id                 = each.value.prefix_list_id
  transit_gateway_attachment_id  = each.value.attachment != null ? local.attachments[each.value.attachment].id : each.value.transit_gateway_attachment_id
  blackhole                      = each.value.blackhole

  lifecycle {
    precondition {
      condition     = each.value.attachment == null ? true : try(local.attachments[each.value.attachment].transit_gateway == each.value.transit_gateway, false)
      error_message = "The attachment of a route must be a key of vpc_attachments, accepted_vpc_attachments or attachment_routing, and be on the same transit gateway as the route table."
    }
  }
}

# The VPC's own routes to the transit gateway. AWS takes them only once the VPC is attached, so the id comes
# from the attachment and not from the transit gateway.
resource "aws_route" "this" {
  for_each = local.vpc_routes

  region = var.region

  route_table_id     = each.value.route_table_id
  transit_gateway_id = aws_ec2_transit_gateway_vpc_attachment.this[each.value.attachment].transit_gateway_id

  destination_cidr_block      = each.value.destination_cidr_block
  destination_ipv6_cidr_block = each.value.destination_ipv6_cidr_block
  destination_prefix_list_id  = each.value.destination_prefix_list_id

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}
