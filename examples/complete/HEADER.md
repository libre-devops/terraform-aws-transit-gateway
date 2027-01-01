<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

**Billed while it exists:** each of the three VPC attachments is charged
[by the hour, and for each GB it sends](https://aws.amazon.com/transit-gateway/pricing/). Nothing else in it
is.

A hub and two workloads, each a VPC with two private subnets in two zones. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies
the stack then always destroys it.

| From | To | Result |
|------|----|--------|
| A workload | The hub | Arrives: the `workloads` route table learns the hub's range. |
| The hub | A workload | Arrives: the `hub` route table learns the range of each workload. |
| A workload | The other workload | Dropped by the blackhole route for `workloads_cidr_block`. |
| A workload | Anywhere else | Goes to the hub, which has no way out in this example. |

Each VPC sends its traffic to the transit gateway with a route in its own private route table, from
`vpc_routes`: the hub for `workloads_cidr_block`, and a workload for everything outside its own range. A
security group still has to let the traffic in.

The plan warns that the VPCs have no flow logs, which test VPCs can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
