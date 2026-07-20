# terraform-aws-elastic-ip — SCOPE

Standalone module for a single Elastic IP — a static, region-scoped public IPv4
address. It allocates the address (Amazon-provided by default, with optional
BYOIP / IPAM / CoIP / edge sources) and optionally associates it with an EC2
instance or network interface. A single module call yields one taggable,
VPC-domain EIP that is **unassociated by default**.

- **Module type:** Standalone (single resource)
- **Resource managed:** `aws_eip.this`

## Single resource managed

- `aws_eip` — the Elastic IP allocation (allocation source + optional
  association + tags + timeouts). No sub-resources; associations to instances/
  ENIs are done in-place via the resource's own arguments. (For pre-existing or
  handed-out EIPs, callers use `aws_eip_association` separately, wiring this
  module's `allocation_id`.)

## Out-of-scope (consumed by reference)

Referenced by id/ARN, never created here:

- The EC2 instance (`instance`) or network interface (`network_interface`) the
  address associates with — by id.
- NAT gateways / load balancers — they consume `allocation_id`; **do not** set
  `instance`/`network_interface` for those (AWS owns that association).
- BYOIP pools (`public_ipv4_pool` / `address`), IPAM pools (`ipam_pool_id`),
  CoIP pools (`customer_owned_ipv4_pool`) — provisioned outside this module.
- Route 53 records / firewall allow-lists that consume `public_ip`.

## Required IAM permissions

Least-privilege actions the executing Terraform identity needs:

| Action | Required for |
|---|---|
| `ec2:AllocateAddress` | Allocate the EIP (create) |
| `ec2:ReleaseAddress` | Release the EIP (destroy) |
| `ec2:DescribeAddresses` | Read / refresh state (not ARN-scopable) |
| `ec2:DescribeAddressesAttribute` | Read PTR / address attributes |
| `ec2:AssociateAddress` | When `instance` / `network_interface` / `associate_with_private_ip` is set |
| `ec2:DisassociateAddress` | Changing/clearing an association (update/destroy) |
| `ec2:CreateTags` | Request-time tagging at allocation |
| `ec2:DeleteTags` | Tag updates/removal |

Conditional (only with the matching variable):

| Action / access | Required for |
|---|---|
| IPAM pool access (`ec2:GetIpamPoolAllocations` + pool ARN) | `ipam_pool_id` |
| BYOIP pool access (`ec2:DescribePublicIpv4Pools`) | `public_ipv4_pool` / `address` |
| CoIP pool access on Outposts | `customer_owned_ipv4_pool` |

- **No service-linked role** is created by `aws_eip`; `iam:CreateServiceLinkedRole`
  is **not** required.
- `Describe*` calls do not support resource-level permissions — they cannot be
  ARN-scoped.

## AWS Prerequisites

- **Service-linked roles:** none required.
- **Account opt-ins:** none for a standard Amazon-provided address. Advanced
  sources require prior provisioning — BYOIP CIDR advertised, IPAM pool created
  with a public IPv4 CIDR, CoIP pool on an Outpost, or an enabled Local Zone /
  Wavelength border group.
- **IGW dependency:** associating an EIP within a VPC may require an Internet
  Gateway to exist first — add an explicit `depends_on` when creating both in
  one plan.
- **Region constraints:** none. EIPs are **regional** (no us-east-1 global
  constraint). The module inherits the caller's provider region; it declares no
  `region` variable.
- **Service quotas:** default **5 EIPs per Region per account** (adjustable via
  Service Quotas).
- **Cost:** AWS bills all public IPv4 addresses (incl. idle EIPs) hourly since
  1 Feb 2024 — release unused addresses.

## Emits

| Output | Description | Typically consumed by |
|---|---|---|
| `id` | Allocation id (`eipalloc-...`); equals `allocation_id` for a VPC EIP | references / CLI |
| `arn` | `arn:aws:ec2:<region>:<account>:elastic-ip/<allocation-id>` | IAM/SCP conditions, AWS Config rules |
| `tags_all` | All tags incl. provider `default_tags` (resource tags win) | governance / audit |
| `allocation_id` | Allocation id | `aws_nat_gateway.allocation_id`, `aws_eip_association`, `aws_lb` subnet mapping |
| `public_ip` | Allocated public IPv4 address | Route 53 records, firewall allow-lists, partner whitelists |
| `public_dns` / `private_dns` | DNS names (VPC) | DNS / discovery |
| `private_ip` | Bound private IP (if associated) | diagnostics |
| `ptr_record` | Reverse DNS (PTR) record | mail / compliance |
| `carrier_ip` / `customer_owned_ip` | Wavelength / CoIP address | edge / Outposts |
| `association_id` | `eipassoc-...`; empty when unassociated | association tracking |
| `domain` | EIP domain (`"vpc"`) | audit |

> Primary outputs: **`id` + `arn` + `tags_all`.** `allocation_id` and
> `public_ip` are the real cross-resource references in practice.

## Provider gotchas (from authoring)

- **Allocation-source fields are FORCE-NEW** — `domain`, `address`,
  `public_ipv4_pool`, `customer_owned_ipv4_pool`, `ipam_pool_id`,
  `network_border_group`. Changing any reallocates the address → new
  `eipalloc-...` id **and a new public IP**.
- **Association fields update in place** — `instance`, `network_interface`,
  `associate_with_private_ip` re-associate the existing address (no new IP).
- **`instance` ⇎ `network_interface`** are mutually exclusive (AWS
  `AssociateAddress` accepts only one); the module enforces this with a
  `validation {}`.
- **`address` ⇎ `public_ipv4_pool`** are mutually exclusive — the API silently
  ignores `public_ipv4_pool` when `address` is set; the module rejects the
  combination.
- **`associate_with_private_ip` needs a target** — module validation requires
  `instance` or `network_interface`.
- **Do NOT set `instance`/`network_interface` for NAT gateways or load
  balancers** — pass `allocation_id` to that resource and let AWS own the
  association; otherwise `AuthFailure` / perpetual diff.
- **Tags only on VPC EIPs** — `tags` are ignored when `domain = "standard"`.
- **`tags` vs `tags_all`** — `var.tags` flows to `aws_eip.this`; `tags_all` is
  the merge over provider `default_tags` (resource tags win). `default_tags` is
  the caller's concern, never set here.
- **`id == allocation_id`** for VPC EIPs; `arn` is rarely the reference type —
  most consumers use `allocation_id` / `public_ip`.
- **Destroy ordering** — `ReleaseAddress` can contend with a NAT gateway still
  tearing down; raise `timeouts.delete` (AWS default 3m). `aws_eip` has **no
  create timeout**.
- **Eventual consistency** — a fresh allocation may not be immediately usable by
  a dependent association; transient failures succeed on retry.
- **No encryption / KMS surface** — an EIP carries no data at rest, so there is
  no `kms_key_arn` variable; secure-by-default here is structural (VPC,
  unassociated, Amazon-provided).
