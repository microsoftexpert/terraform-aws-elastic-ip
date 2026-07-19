###############################################################################
# Primary outputs (id + arn)
#
# For a VPC EIP, id and allocation_id are the same value (eipalloc-...). The
# allocation_id is the canonical cross-resource reference: it is what you wire
# into aws_nat_gateway.allocation_id, aws_lb (via the subnet mapping), and
# aws_eip_association.allocation_id.
###############################################################################

output "id" {
 description = "The EIP allocation id (eipalloc-...). For a VPC EIP this equals allocation_id."
 value = aws_eip.this.id
}

output "arn" {
 description = <<EOT
The ARN of the Elastic IP (cross-resource reference type:
arn:aws:ec2:<region>:<account>:elastic-ip/<allocation-id>). Used by IAM policy /
SCP conditions and Config rules. Note: most EIP consumers reference the
allocation_id, not the ARN.
EOT
 value = aws_eip.this.arn
}

output "allocation_id" {
 description = "Allocation id of the EIP (eipalloc-...). Wire into aws_nat_gateway.allocation_id, aws_eip_association, and aws_lb subnet mappings."
 value = aws_eip.this.allocation_id
}

###############################################################################
# Addressing
###############################################################################

output "public_ip" {
 description = "The allocated public IPv4 address. Consumed by DNS records (Route 53), firewall/allow-lists, and partner whitelists."
 value = aws_eip.this.public_ip
}

output "public_dns" {
 description = "Public DNS name associated with the EIP (computed per the VPC DNS guide; populated for VPC EIPs with DNS hostnames enabled)."
 value = aws_eip.this.public_dns
}

output "private_ip" {
 description = "Private IPv4 address the EIP is bound to (if associated within a VPC)."
 value = aws_eip.this.private_ip
}

output "private_dns" {
 description = "Private DNS name associated with the EIP (if in a VPC)."
 value = aws_eip.this.private_dns
}

output "ptr_record" {
 description = "The reverse DNS (PTR) record for the IP address, if one is configured."
 value = aws_eip.this.ptr_record
}

output "carrier_ip" {
 description = "Carrier IP address (Wavelength deployments); empty otherwise."
 value = aws_eip.this.carrier_ip
}

output "customer_owned_ip" {
 description = "Customer-owned IP address when allocated from a CoIP pool (Outposts); empty otherwise."
 value = aws_eip.this.customer_owned_ip
}

###############################################################################
# Association
###############################################################################

output "association_id" {
 description = "ID representing the EIP's association with an instance / ENI (eipassoc-...). Empty when the address is unassociated."
 value = aws_eip.this.association_id
}

output "domain" {
 description = "The domain of the EIP (\"vpc\")."
 value = aws_eip.this.domain
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the EIP, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_eip.this.tags_all
}
