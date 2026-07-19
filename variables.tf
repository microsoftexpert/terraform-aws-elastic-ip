###############################################################################
# Domain (EIP type)
#
# aws_eip has no required arguments and no "name" argument — its identity is the
# allocation AWS assigns (eipalloc-...). domain is the foundational choice that
# defines what kind of address this is, so it leads the file.
###############################################################################

variable "domain" {
 description = <<EOT
Indicates whether the EIP is for use in a VPC. FORCE-NEW — changing the domain
reallocates the address (yielding a new eipalloc-... id and a new public IP).

Defaults to "vpc", which is the only domain AWS still supports: EC2-Classic
networking ("standard") was fully retired in August 2022. The legacy value is
permitted by the validation purely so pre-existing state can be described, but
new EIPs must be "vpc". Tags are only honored on VPC EIPs.
EOT
 type = string
 default = "vpc"

 validation {
 condition = contains(["vpc", "standard"], var.domain)
 error_message = "domain must be \"vpc\" (the only domain AWS supports; \"standard\"/EC2-Classic was retired in 2022)."
 }
}

###############################################################################
# Allocation source (all FORCE-NEW)
#
# These determine how the address is allocated. They are immutable on the
# provider — changing any of them releases and re-allocates the EIP, producing a
# new public IP. Leave all null to allocate a standard Amazon-provided address.
###############################################################################

variable "address" {
 description = <<EOT
Specific IP address to recover from an EC2 BYOIP (Bring Your Own IP) pool.
FORCE-NEW. Null (default) lets AWS pick the address. Only valid for VPC EIPs.
Mutually exclusive with public_ipv4_pool — if both are set the AWS API silently
ignores public_ipv4_pool, so this module rejects the combination.
EOT
 type = string
 default = null
}

variable "public_ipv4_pool" {
 description = <<EOT
EC2 IPv4 address pool to allocate from: either "amazon" (the default
Amazon-provided pool) or a BYOIP pool id (ipv4pool-ec2-...). FORCE-NEW. Null
(default) is equivalent to "amazon". Only valid for VPC EIPs. Mutually exclusive
with address.
EOT
 type = string
 default = null

 # address and public_ipv4_pool are mutually exclusive (the API ignores
 # public_ipv4_pool when address is supplied).
 validation {
 condition = !(var.address != null && var.public_ipv4_pool != null)
 error_message = "Set either address or public_ipv4_pool, not both (the API ignores public_ipv4_pool when address is supplied)."
 }

 # Both pool/address options are VPC-only.
 validation {
 condition = (var.address == null && var.public_ipv4_pool == null) || var.domain == "vpc"
 error_message = "address and public_ipv4_pool are only valid for VPC EIPs — set domain = \"vpc\"."
 }
}

variable "customer_owned_ipv4_pool" {
 description = <<EOT
ID of a customer-owned IPv4 address pool (CoIP) on AWS Outposts to allocate the
address from. FORCE-NEW. Null (default) allocates from the standard Amazon pool.
Use only for Outposts deployments with a provisioned CoIP pool.
EOT
 type = string
 default = null
}

variable "ipam_pool_id" {
 description = <<EOT
ID of an IPAM pool (ipam-pool-...) with an Amazon-provided or BYOIP public IPv4
CIDR provisioned to it, used as the allocation source. FORCE-NEW. Null (default)
allocates outside of IPAM. Use to centralize public-IPv4 allocation/auditing
through IP Address Manager.
EOT
 type = string
 default = null
}

variable "network_border_group" {
 description = <<EOT
Location (network border group) from which the IP address is advertised — e.g. a
Local Zone or Wavelength border group such as "us-west-2-lax-1". FORCE-NEW. Null
(default) advertises from the Region's default border group. Set only when the
address must be pinned to a specific zone/edge location.
EOT
 type = string
 default = null
}

###############################################################################
# Association (updatable in place)
#
# These bind the EIP to a target. They are NOT force-new — changing them
# re-associates the existing address. Per AWS, set the instance OR the network
# interface, never both. For NAT gateways and load balancers do NOT set these;
# pass the EIP allocation_id to that resource instead and let AWS own the
# association (otherwise you get AuthFailure / perpetual-diff errors).
###############################################################################

variable "instance" {
 description = <<EOT
EC2 instance id to associate the EIP with. Updatable in place. Null (default)
leaves the address unassociated. Mutually exclusive with network_interface
(specify one or the other, not both). Do not use for NAT gateways or load
balancers — wire allocation_id into those resources instead.
EOT
 type = string
 default = null
}

variable "network_interface" {
 description = <<EOT
Network interface id (eni-...) to associate the EIP with. Updatable in place.
Null (default) leaves the address unassociated. Mutually exclusive with instance.
Required (instead of instance) when the target instance has more than one ENI.
EOT
 type = string
 default = null

 # instance and network_interface are mutually exclusive (AWS: undefined
 # behavior if both are set).
 validation {
 condition = !(var.instance != null && var.network_interface != null)
 error_message = "Set either instance or network_interface, not both (AWS AssociateAddress accepts only one)."
 }
}

variable "associate_with_private_ip" {
 description = <<EOT
Primary or secondary private IPv4 address (on the target instance / ENI) to bind
the EIP to. Updatable in place. Null (default) binds to the target's primary
private IP. Only meaningful together with instance or network_interface, so the
module rejects setting it without an association target.
EOT
 type = string
 default = null

 # associate_with_private_ip is only meaningful with an association target.
 validation {
 condition = var.associate_with_private_ip == null || var.instance != null || var.network_interface != null
 error_message = "associate_with_private_ip requires an association target — also set instance or network_interface."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to the Elastic IP. These merge with provider-level
default_tags; resource tags win on key conflict. The computed tags_all output
reflects the merged set. Note: AWS only honors tags on VPC EIPs (domain = "vpc").
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeouts for the Elastic IP. AWS defaults: read 15m,
update 5m, delete 3m. aws_eip has no create timeout. Raise delete if EIP release
contends with a slow disassociation (e.g. a NAT gateway still tearing down).
EOT
 type = object({
 read = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
