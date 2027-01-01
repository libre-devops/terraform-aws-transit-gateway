# The secure defaults of this module's transit gateways. In an HCP Terraform or Terraform Enterprise policy set they
# check every aws_ec2_transit_gateway in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource_policy "aws_ec2_transit_gateway" "default_route_table_association_is_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.default_route_table_association == "disable"
    error_message = "Set default_route_table_association to \"disable\", so that an attachment uses only the route table it is given."
  }
}

resource_policy "aws_ec2_transit_gateway" "default_route_table_propagation_is_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.default_route_table_propagation == "disable"
    error_message = "Set default_route_table_propagation to \"disable\", so that only the route tables you choose learn the way to an attachment."
  }
}

resource_policy "aws_ec2_transit_gateway" "shared_attachments_are_not_accepted_automatically" {
  enforcement_level = "advisory"

  enforce {
    # Unset is "disable".
    condition     = attrs.auto_accept_shared_attachments != "enable"
    error_message = "Set auto_accept_shared_attachments to \"disable\", so that an attachment another account asks for waits until somebody accepts it."
  }
}

resource_policy "aws_ec2_transit_gateway" "transit_gateway_has_a_name" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::try(attrs.tags["Name"] != null && attrs.tags["Name"] != "", false)
    error_message = "Set a Name tag, because a transit gateway has no other name than its id."
  }
}
