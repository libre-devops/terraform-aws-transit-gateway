variable "accepted_vpc_attachments" {
  description = <<-EOT
    VPC attachments to accept, keyed by name, which becomes the Name tag. Each one was asked for by
    another account on a transit gateway of this account that is shared with it, and carries nothing
    until it is accepted. transit_gateway_attachment_id is the id of the attachment, which the other
    account has.

    transit_gateway, route_table, propagate_to, replace_existing_association and the two
    transit_gateway_default_route_table_ settings work as in vpc_attachments. transit_gateway is a key of
    transit_gateways, and only route_table and propagate_to need it. Without it the attachment does not
    join the default route tables of its gateway.

    Taking an entry out deletes the attachment, for the other account as well. tags are added to the
    module's tags.
  EOT
  type = map(object({
    transit_gateway_attachment_id = string
    transit_gateway               = optional(string)

    route_table                  = optional(string)
    propagate_to                 = optional(set(string), [])
    replace_existing_association = optional(bool, false)

    transit_gateway_default_route_table_association = optional(bool)
    transit_gateway_default_route_table_propagation = optional(bool)

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.accepted_vpc_attachments) : name != "" && !strcontains(name, "/")])
    error_message = "The name of an attachment must not be empty or have a slash in it."
  }

  validation {
    condition     = length(setintersection(keys(var.accepted_vpc_attachments), keys(var.vpc_attachments))) == 0
    error_message = "An attachment in accepted_vpc_attachments has the name of one in vpc_attachments. A route names its attachment by key, so each needs a name of its own."
  }

  validation {
    condition     = alltrue([for attachment in values(var.accepted_vpc_attachments) : can(regex("^tgw-attach-[0-9a-f]+$", attachment.transit_gateway_attachment_id))])
    error_message = "transit_gateway_attachment_id must be the id of an attachment, such as tgw-attach-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for attachment in values(var.accepted_vpc_attachments) : attachment.transit_gateway == null ? true : contains(keys(var.transit_gateways), attachment.transit_gateway)])
    error_message = "transit_gateway must be a key of transit_gateways. Leave it out for a transit gateway made elsewhere."
  }

  validation {
    condition = alltrue([
      for attachment in values(var.accepted_vpc_attachments) : length(setsubtract(
        concat(attachment.route_table == null ? [] : [attachment.route_table], tolist(attachment.propagate_to)),
        attachment.transit_gateway == null ? [] : try(keys(var.transit_gateways[attachment.transit_gateway].route_tables), [])
      )) == 0
    ])
    error_message = "route_table and propagate_to must be keys of the route_tables of the attachment's own transit gateway, and need transit_gateway."
  }

  validation {
    condition     = alltrue([for attachment in values(var.accepted_vpc_attachments) : attachment.route_table == null || attachment.transit_gateway_default_route_table_association != true])
    error_message = "An attachment is associated with one route table, so it takes route_table or transit_gateway_default_route_table_association = true, not both."
  }
}

variable "attachment_routing" {
  description = <<-EOT
    Routing of attachments made elsewhere, keyed by a name of your own: a VPN connection, a peering or a
    Direct Connect gateway on a transit gateway of this call, or a VPC attachment from another call. Each
    one takes transit_gateway_attachment_id, by reference, and transit_gateway, a key of
    transit_gateways.

    route_table and propagate_to work as in vpc_attachments, and a route can name the entry in
    attachment. A peering attachment propagates nothing, so it takes static routes only.
    replace_existing_association takes the attachment off the route table it is on. Unset means true when
    the transit gateway puts its attachments on its default route table, and false when it does not.

    This is a variable of its own so that an attachment that needs the id of a transit gateway of this
    call can be routed in the same run.
  EOT
  type = map(object({
    transit_gateway_attachment_id = string
    transit_gateway               = string

    route_table                  = optional(string)
    propagate_to                 = optional(set(string), [])
    replace_existing_association = optional(bool)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.attachment_routing) : name != "" && !strcontains(name, "/")])
    error_message = "A name in attachment_routing must not be empty or have a slash in it."
  }

  validation {
    condition     = length(setintersection(keys(var.attachment_routing), concat(keys(var.vpc_attachments), keys(var.accepted_vpc_attachments)))) == 0
    error_message = "attachment_routing is for attachments made elsewhere, and has a name that is in vpc_attachments or accepted_vpc_attachments too. Those take route_table and propagate_to themselves."
  }

  validation {
    condition     = alltrue([for attachment in values(var.attachment_routing) : can(regex("^tgw-attach-[0-9a-f]+$", attachment.transit_gateway_attachment_id))])
    error_message = "transit_gateway_attachment_id must be the id of an attachment, such as tgw-attach-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for attachment in values(var.attachment_routing) : contains(keys(var.transit_gateways), attachment.transit_gateway)])
    error_message = "transit_gateway must be a key of transit_gateways: an attachment is routed by the call that makes its transit gateway."
  }

  validation {
    condition = alltrue([
      for attachment in values(var.attachment_routing) : length(setsubtract(
        concat(attachment.route_table == null ? [] : [attachment.route_table], tolist(attachment.propagate_to)),
        try(keys(var.transit_gateways[attachment.transit_gateway].route_tables), [])
      )) == 0
    ])
    error_message = "route_table and propagate_to must be keys of the route_tables of the attachment's own transit gateway."
  }
}

variable "region" {
  description = "Region to create everything in, which has to be the Region of the VPCs. Unset means the provider's region."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the transit gateways, their route tables and the VPC attachments. Each one also gets a Name tag, which is its own name."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "transit_gateways" {
  description = <<-EOT
    Transit gateways to create, keyed by name, which becomes the Name tag. None of the inputs is
    required, so {} is a transit gateway.

    Secure defaults, each of which can be changed for a transit gateway:
    - default_route_table_association = "disable" and default_route_table_propagation = "disable", so an
      attachment reaches nothing until it is given a route table. With "enable", the default of AWS,
      every attachment is on one route table that learns every route.
    - auto_accept_shared_attachments = "disable", so an attachment another account asks for waits until
      it is in accepted_vpc_attachments.

    ROUTE TABLES: route_tables is a map of route tables, keyed by a name of your own, which becomes the
    Name tag. The outputs are keyed `<transit gateway>/<route table>`, so no name has a slash in it.
    vpc_attachments, accepted_vpc_attachments and attachment_routing say which attachments use a route
    table and which ones it learns routes from.

    ROUTES: routes is a map of the static routes of a route table, keyed by a name of your own. Each one
    has one destination:
    - destination_cidr_block, an IPv4 or IPv6 range that is known at plan.
    - prefix_list_id, the id of a prefix list, by reference.
    And it goes to one of these:
    - attachment, a key of vpc_attachments, accepted_vpc_attachments or attachment_routing.
    - transit_gateway_attachment_id, for an attachment that no other input names. One that is made from
      the id of this transit gateway, such as a VPN connection's, goes in attachment_routing, because
      Terraform refuses the circle that it makes here.
    - blackhole = true, which drops the traffic.

    The rest are the defaults of AWS: dns_support = "enable", vpn_ecmp_support = "enable" and
    multicast_support = "disable". Left to AWS unless given:
    - amazon_side_asn, the private ASN of the AWS side of a BGP session, which is 64512.
    - description.
    - encryption_support, which encrypts the traffic between VPCs that enforce VPC Encryption Control. It
      is off, and cannot be on together with security group referencing or multicast.
    - security_group_referencing_support, which lets a security group rule name a group in another
      attached VPC. It is off.
    - transit_gateway_cidr_blocks, the addresses for Connect peers, private IP VPNs and Client VPN. Up to
      five ranges, each a /24 or larger for IPv4 and a /64 or larger for IPv6.

    Turning either default route table setting from "disable" to "enable", or changing multicast_support,
    makes a new transit gateway. tags are added to the module's tags. timeouts sets the timeouts of the
    transit gateway; each key left unset uses the provider's default.
  EOT
  type = map(object({
    description     = optional(string)
    amazon_side_asn = optional(number)

    default_route_table_association = optional(string, "disable")
    default_route_table_propagation = optional(string, "disable")
    auto_accept_shared_attachments  = optional(string, "disable")

    dns_support                        = optional(string, "enable")
    vpn_ecmp_support                   = optional(string, "enable")
    multicast_support                  = optional(string, "disable")
    encryption_support                 = optional(string)
    security_group_referencing_support = optional(string)
    transit_gateway_cidr_blocks        = optional(set(string))

    route_tables = optional(map(object({
      routes = optional(map(object({
        destination_cidr_block = optional(string)
        prefix_list_id         = optional(string)

        attachment                    = optional(string)
        transit_gateway_attachment_id = optional(string)
        blackhole                     = optional(bool, false)
      })), {})

      tags = optional(map(string), {})
    })), {})

    tags = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name in concat(keys(var.transit_gateways), flatten([
        for gateway in values(var.transit_gateways) : [keys(gateway.route_tables), [for table in values(gateway.route_tables) : keys(table.routes)]]
      ])) : name != "" && !strcontains(name, "/")
    ])
    error_message = "A name must not be empty or have a slash in it: the outputs are keyed \"<transit gateway>/<route table>\"."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for setting in [
          gateway.default_route_table_association, gateway.default_route_table_propagation, gateway.auto_accept_shared_attachments, gateway.dns_support,
          gateway.vpn_ecmp_support, gateway.multicast_support, gateway.encryption_support, gateway.security_group_referencing_support
        ] : setting == null ? true : contains(["enable", "disable"], setting)
      ]
    ]))
    error_message = "default_route_table_association, default_route_table_propagation, auto_accept_shared_attachments, dns_support, vpn_ecmp_support, multicast_support, encryption_support and security_group_referencing_support must be enable or disable."
  }

  validation {
    condition = alltrue([
      for gateway in values(var.transit_gateways) : gateway.amazon_side_asn == null ? true : floor(gateway.amazon_side_asn) == gateway.amazon_side_asn && (
        (gateway.amazon_side_asn >= 64512 && gateway.amazon_side_asn <= 65534) || (gateway.amazon_side_asn >= 4200000000 && gateway.amazon_side_asn <= 4294967294)
      )
    ])
    error_message = "amazon_side_asn must be a private ASN: 64512 to 65534, or 4200000000 to 4294967294."
  }

  validation {
    condition = alltrue([
      for gateway in values(var.transit_gateways) : gateway.encryption_support != "enable" || (gateway.security_group_referencing_support != "enable" && gateway.multicast_support != "enable")
    ])
    error_message = "encryption_support = \"enable\" does not work with security_group_referencing_support or multicast_support, so leave those two off."
  }

  validation {
    condition = alltrue([
      for gateway in values(var.transit_gateways) : gateway.transit_gateway_cidr_blocks == null ? true : length(gateway.transit_gateway_cidr_blocks) <= 5 && alltrue([
        for range in gateway.transit_gateway_cidr_blocks :
        can(cidrhost(range, 0)) && try(tonumber(split("/", range)[1]) <= (strcontains(range, ":") ? 64 : 24), false) && !startswith(range, "169.254.")
      ])
    ])
    error_message = "transit_gateway_cidr_blocks takes up to five ranges, each a /24 or larger for IPv4 and a /64 or larger for IPv6, and none of them in 169.254.0.0/16."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [for table in values(gateway.route_tables) : [for route in values(table.routes) : (route.destination_cidr_block == null) != (route.prefix_list_id == null)]]
    ]))
    error_message = "Each route needs one destination: destination_cidr_block or prefix_list_id, not both."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for table in values(gateway.route_tables) : [
          for route in values(table.routes) : length([for given in [route.attachment != null, route.transit_gateway_attachment_id != null, route.blackhole] : given if given]) == 1
        ]
      ]
    ]))
    error_message = "Each route needs exactly one of attachment, transit_gateway_attachment_id and blackhole = true."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for table in values(gateway.route_tables) : [for route in values(table.routes) : route.destination_cidr_block == null ? true : can(cidrhost(route.destination_cidr_block, 0))]
      ]
    ]))
    error_message = "destination_cidr_block must be an IPv4 or IPv6 CIDR range, such as 10.0.0.0/8 or 2001:db8::/32."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for table in values(gateway.route_tables) : [for route in values(table.routes) : route.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", route.prefix_list_id))]
      ]
    ]))
    error_message = "prefix_list_id must be the id of a prefix list, such as pl-0123456789abcdef0."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for table in values(gateway.route_tables) : [
          for route in values(table.routes) : route.transit_gateway_attachment_id == null ? true : can(regex("^tgw-attach-[0-9a-f]+$", route.transit_gateway_attachment_id))
        ]
      ]
    ]))
    error_message = "transit_gateway_attachment_id must be the id of an attachment, such as tgw-attach-0123456789abcdef0. For an attachment of this call use attachment."
  }

  validation {
    condition = alltrue(flatten([
      for gateway in values(var.transit_gateways) : [
        for table in values(gateway.route_tables) : [
          for destinations in [[for route in values(table.routes) : route.destination_cidr_block if route.destination_cidr_block != null]] : length(distinct(destinations)) == length(destinations)
        ]
      ]
    ]))
    error_message = "A route table has two routes to one destination."
  }
}

variable "vpc_attachments" {
  description = <<-EOT
    VPC attachments to create, keyed by name, which becomes the Name tag. Each one takes vpc_id, by
    reference, subnet_ids and one transit gateway: transit_gateway, a key of transit_gateways, or
    transit_gateway_id for one made elsewhere, such as one that another account shares.

    subnet_ids has one subnet for each Availability Zone that is to reach the transit gateway. Nothing in
    a zone without one reaches it.

    ROUTING, for an attachment with transit_gateway:
    - route_table is the key of the one route table that the attachment is associated with: where the
      traffic that comes from the VPC is looked up.
    - propagate_to is the keys of the route tables that learn the ranges of the VPC.
    An attachment with neither reaches nothing. For one with transit_gateway_id, the owner of the transit
    gateway does this.

    VPC ROUTES: vpc_routes is a map of the routes that the VPC sends to the transit gateway, keyed by a
    name of your own. Each one has route_table_id, by reference, and one destination:
    destination_cidr_block, destination_ipv6_cidr_block or destination_prefix_list_id. They are made once
    the VPC is attached, which AWS asks for, so they are here and not with the VPC.

    The rest are the defaults of AWS: dns_support = "enable", ipv6_support = "disable" and
    appliance_mode_support = "disable". Set appliance_mode_support = "enable" for a VPC with a stateful
    firewall, so that both directions of a flow use one Availability Zone.
    security_group_referencing_support is left to AWS, which turns it on, and works only when the transit
    gateway has it as well.

    transit_gateway_default_route_table_association and transit_gateway_default_route_table_propagation
    put the attachment on the default route tables of the transit gateway. Unset follows the setting of a
    transit gateway of this call, except that an attachment with a route_table is never associated with
    the default one. With transit_gateway_id, unset sends nothing, because neither can be set on a transit
    gateway of another account. When this account has made it elsewhere, set both to false to keep the
    attachment off the default route tables.

    replace_existing_association = true takes the attachment off a route table it is already on. tags are
    added to the module's tags. timeouts in vpc_routes sets the timeouts of a VPC route; each key left unset
    uses the provider's default.
  EOT
  type = map(object({
    vpc_id     = string
    subnet_ids = list(string)

    transit_gateway    = optional(string)
    transit_gateway_id = optional(string)

    route_table                  = optional(string)
    propagate_to                 = optional(set(string), [])
    replace_existing_association = optional(bool, false)

    vpc_routes = optional(map(object({
      route_table_id              = string
      destination_cidr_block      = optional(string)
      destination_ipv6_cidr_block = optional(string)
      destination_prefix_list_id  = optional(string)

      timeouts = optional(object({
        create = optional(string)
        update = optional(string)
        delete = optional(string)
      }), {})
    })), {})

    appliance_mode_support             = optional(string, "disable")
    dns_support                        = optional(string, "enable")
    ipv6_support                       = optional(string, "disable")
    security_group_referencing_support = optional(string)

    transit_gateway_default_route_table_association = optional(bool)
    transit_gateway_default_route_table_propagation = optional(bool)

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for name in concat(keys(var.vpc_attachments), flatten([for attachment in values(var.vpc_attachments) : keys(attachment.vpc_routes)])) : name != "" && !strcontains(name, "/")
    ])
    error_message = "The name of an attachment, or of one of its vpc_routes, must not be empty or have a slash in it."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : (attachment.transit_gateway == null) != (attachment.transit_gateway_id == null)])
    error_message = "Each attachment needs either transit_gateway, a key of transit_gateways, or transit_gateway_id."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : attachment.transit_gateway == null ? true : contains(keys(var.transit_gateways), attachment.transit_gateway)])
    error_message = "transit_gateway must be a key of transit_gateways. For a transit gateway made elsewhere use transit_gateway_id."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : attachment.transit_gateway_id == null ? true : can(regex("^tgw-[0-9a-f]+$", attachment.transit_gateway_id))])
    error_message = "transit_gateway_id must be the id of a transit gateway, such as tgw-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : can(regex("^vpc-[0-9a-f]+$", attachment.vpc_id))])
    error_message = "vpc_id must be the id of a VPC, such as vpc-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : length(attachment.subnet_ids) > 0])
    error_message = "An attachment needs at least one subnet in subnet_ids, and one in each Availability Zone that is to reach the transit gateway."
  }

  validation {
    condition     = alltrue(flatten([for attachment in values(var.vpc_attachments) : [for id in attachment.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]]))
    error_message = "subnet_ids must be ids of subnets, such as subnet-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for attachment in values(var.vpc_attachments) : length(setsubtract(
        concat(attachment.route_table == null ? [] : [attachment.route_table], tolist(attachment.propagate_to)),
        attachment.transit_gateway == null ? [] : try(keys(var.transit_gateways[attachment.transit_gateway].route_tables), [])
      )) == 0
    ])
    error_message = "route_table and propagate_to must be keys of the route_tables of the attachment's own transit gateway. An attachment with transit_gateway_id takes neither: the owner of the transit gateway routes it."
  }

  validation {
    condition     = alltrue([for attachment in values(var.vpc_attachments) : attachment.route_table == null || attachment.transit_gateway_default_route_table_association != true])
    error_message = "An attachment is associated with one route table, so it takes route_table or transit_gateway_default_route_table_association = true, not both."
  }

  validation {
    condition = alltrue(flatten([
      for attachment in values(var.vpc_attachments) : [
        for setting in [attachment.appliance_mode_support, attachment.dns_support, attachment.ipv6_support, attachment.security_group_referencing_support] : setting == null ? true : contains(["enable", "disable"], setting)
      ]
    ]))
    error_message = "appliance_mode_support, dns_support, ipv6_support and security_group_referencing_support must be enable or disable."
  }

  validation {
    condition = alltrue(flatten([
      for attachment in values(var.vpc_attachments) : [
        for route in values(attachment.vpc_routes) : length([
          for destination in [route.destination_cidr_block, route.destination_ipv6_cidr_block, route.destination_prefix_list_id] : true if destination != null
        ]) == 1
      ]
    ]))
    error_message = "Each of vpc_routes needs exactly one of destination_cidr_block, destination_ipv6_cidr_block and destination_prefix_list_id."
  }

  validation {
    condition     = alltrue(flatten([for attachment in values(var.vpc_attachments) : [for route in values(attachment.vpc_routes) : can(regex("^rtb-[0-9a-f]+$", route.route_table_id))]]))
    error_message = "route_table_id must be the id of a route table of the VPC, such as rtb-0123456789abcdef0."
  }

  validation {
    condition = alltrue(flatten([
      for attachment in values(var.vpc_attachments) : [for route in values(attachment.vpc_routes) : route.destination_cidr_block == null ? true : can(cidrnetmask(route.destination_cidr_block))]
    ]))
    error_message = "destination_cidr_block in vpc_routes must be an IPv4 CIDR range, such as 10.0.0.0/8. An IPv6 range goes in destination_ipv6_cidr_block."
  }

  validation {
    condition = alltrue(flatten([
      for attachment in values(var.vpc_attachments) : [
        for route in values(attachment.vpc_routes) : route.destination_ipv6_cidr_block == null ? true : can(cidrhost(route.destination_ipv6_cidr_block, 0)) && strcontains(route.destination_ipv6_cidr_block, ":")
      ]
    ]))
    error_message = "destination_ipv6_cidr_block must be an IPv6 CIDR range, such as 2001:db8::/32."
  }

  validation {
    condition = alltrue(flatten([
      for attachment in values(var.vpc_attachments) : [
        for route in values(attachment.vpc_routes) : route.destination_prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", route.destination_prefix_list_id))
      ]
    ]))
    error_message = "destination_prefix_list_id must be the id of a prefix list, such as pl-0123456789abcdef0."
  }
}
