terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # encryption_support arrived in 6.25.0, which can crash on it. 6.26.0 does not.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.26.0, < 7.0.0"
    }
  }
}
