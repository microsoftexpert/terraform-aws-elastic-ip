###############################################################################
# Elastic IP (EIP)
#
# Allocates a single, region-scoped public IPv4 address for use in a VPC.
#
# There is little to "secure by default" on an EIP itself — it is a public IPv4
# address with no data plane and no encryption surface. The posture this module
# enforces is therefore structural rather than cryptographic:
# - domain defaults to "vpc" (EC2-Classic is retired; VPC EIPs are the only
# modern, taggable form).
# - The address is left UNASSOCIATED by default (no instance / ENI), so a bare
# allocation never silently attaches to a target. Association is an explicit
# opt-in via instance or network_interface.
# - Allocation source is Amazon-provided by default (address / *_pool all null).
#
# Allocation-source arguments (address, *_pool, ipam_pool_id,
# network_border_group) are FORCE-NEW; association arguments (instance,
# network_interface, associate_with_private_ip) update in place.
#
# NOTE: For NAT gateways and load balancers, do NOT set instance /
# network_interface here. Pass this module's allocation_id output into that
# resource and let AWS own the association (otherwise: AuthFailure / drift).
###############################################################################

resource "aws_eip" "this" {
 domain = var.domain

 # Allocation source (FORCE-NEW). All null => standard Amazon-provided address.
 address = var.address
 public_ipv4_pool = var.public_ipv4_pool
 customer_owned_ipv4_pool = var.customer_owned_ipv4_pool
 ipam_pool_id = var.ipam_pool_id
 network_border_group = var.network_border_group

 # Association (updatable in place). Mutually exclusive: instance OR
 # network_interface.
 instance = var.instance
 network_interface = var.network_interface
 associate_with_private_ip = var.associate_with_private_ip

 tags = var.tags

 dynamic "timeouts" {
 for_each = length([for v in values(var.timeouts): v if v != null]) > 0 ? [var.timeouts]: []
 content {
 read = timeouts.value.read
 update = timeouts.value.update
 delete = timeouts.value.delete
 }
 }
}
