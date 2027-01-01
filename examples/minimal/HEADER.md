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
