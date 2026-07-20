# 🌐 AWS **Elastic IP** Terraform Module

> **Allocates a single, region-scoped static public IPv4 address (`aws_eip`) — unassociated and Amazon-provided by default, with explicit opt-in association and full BYOIP / IPAM / CoIP / Outposts support.** Built for the AWS provider **v6.x**.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)
![aws](https://img.shields.io/badge/aws-6.x-FF9900)
![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![type](https://img.shields.io/badge/type-standalone-8957E5)
![resources](https://img.shields.io/badge/resources-1-2E7D32)

---

## 🧩 Overview

- 🌐 Allocates **one** Elastic IP — a static, region-scoped public IPv4 address that survives instance stop/start and lets you remap around instance failure.
- 🔒 **Unassociated by default** — a bare allocation never silently attaches to a target. Association is an explicit opt-in via `instance` **or** `network_interface`.
- 🏷️ **VPC domain by default** (`domain = "vpc"`) — the only modern, taggable form; EC2-Classic (`standard`) was retired in August 2022.
- 🧰 Full allocation-source coverage: standard Amazon pool, **BYOIP** (`address` / `public_ipv4_pool`), **IPAM** (`ipam_pool_id`), **CoIP / Outposts** (`customer_owned_ipv4_pool`), and **edge** locations (`network_border_group`).
- 🔗 Emits `allocation_id`, `public_ip`, and `arn` for clean wiring into NAT gateways, load balancers, `aws_eip_association`, Route 53, and firewall allow-lists.

> 💡 **Why it matters:** A predictable, taggable static address is the anchor for inbound DNS, partner allow-lists, and NAT egress. This module makes the secure structural choices (VPC, unassociated, Amazon-provided) the default and forces every deviation to be explicit.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-elastic-ip` is a **networking foundation** — it consumes nothing required (it stands alone as an address allocator) and is consumed by anything that needs a static public IPv4 anchor.

```mermaid
flowchart LR
 eip["terraform-aws-elastic-ip<br/>(THIS MODULE)"]
 nat["aws_nat_gateway<br/>NAT egress"]
 lb["terraform-aws-lb<br/>NLB static ingress"]
 dns["terraform-aws-route53-zone<br/>A record"]

 eip -->|"allocation_id"| nat
 eip -->|"allocation_id"| lb
 eip -->|"public_ip"| dns

 style eip fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

This module **consumes** nothing required from other `terraform-*` modules (optional `instance` / `network_interface` association targets are external resource ids); it **emits** `allocation_id` and `public_ip` for NAT gateways, load balancers, and DNS — see [Typical wiring](#-typical-wiring).

---

## 🧬 What this module builds

One keystone resource — allocation source and instance/ENI association are both plain arguments on the same resource, with no child resources or dynamic blocks beyond the optional `timeouts` meta-argument.

```mermaid
flowchart TD
 subgraph mod["terraform-aws-elastic-ip"]
 THIS["aws_eip.this<br/>(keystone)<br/>allocation source + optional association"]
 end

 style THIS fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

| Resource | Count | Created when |
|---|---|---|
| `aws_eip.this` | 1 | always (keystone; unassociated unless `instance`/`network_interface` is set) |

---

## 📁 Module Structure

```
terraform-aws-elastic-ip/
├── providers.tf # terraform >= 1.12, aws >= 6.0 < 7.0 (no provider{} block)
├── variables.tf # domain, allocation source, association, tags, timeouts
├── main.tf # aws_eip.this
├── outputs.tf # id, arn, allocation_id, public_ip,..., tags_all
├── README.md
└── SCOPE.md
```

---

## ⚙️ Quick Start

Smallest working call — allocate a standard, unassociated VPC EIP:

```hcl
module "nat_eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  tags = {
    Environment = "prod"
    CostCenter  = "networking"
  }
}
```

Wire it into a NAT gateway (let AWS own the association — do **not** set `instance`/`network_interface`):

```hcl
resource "aws_nat_gateway" "this" {
  allocation_id = module.nat_eip.allocation_id
  subnet_id     = module.vpc.public_subnet_ids["az-a"]
}
```

---

## 🔑 Required IAM Permissions

Least-privilege actions the executing Terraform identity needs. Scope to resource ARNs / tag conditions where your account policy allows.

| Action | Required for | Notes |
|---|---|---|
| `ec2:AllocateAddress` | Allocate the EIP (`apply`) | Core create action. Honors `--tag-specification`, so request-time tagging needs this + `ec2:CreateTags`. |
| `ec2:ReleaseAddress` | Release the EIP (`destroy`) | Releases the address back to the pool; the address may later be reassigned to another account. |
| `ec2:DescribeAddresses` | Read / refresh state | Read-only; cannot be ARN-scoped (Describe calls don't support resource-level permissions). |
| `ec2:DescribeAddressesAttribute` | Read PTR / attributes | Used to compute `ptr_record` and related attributes. |
| `ec2:AssociateAddress` | `instance` / `network_interface` / `associate_with_private_ip` | Only needed when the module associates the address. |
| `ec2:DisassociateAddress` | Changing or clearing an association | Needed on update/destroy when an association exists. |
| `ec2:CreateTags` | `tags` at allocation time | Paired with `AllocateAddress` for request-time tagging. |
| `ec2:DeleteTags` | Removing/changing `tags` | Tag updates after creation. |

**Conditional (only when the matching variable is set):**

| Action | Required for | Notes |
|---|---|---|
| `ec2:GetIpamPoolAllocations`, IPAM pool access on the pool ARN | `ipam_pool_id` | Allocating public IPv4 from an IP Address Manager pool. |
| BYOIP pool access (`ec2:DescribePublicIpv4Pools`) | `public_ipv4_pool` / `address` | Recovering a specific address from a provisioned BYOIP pool. |
| CoIP pool access on Outposts | `customer_owned_ipv4_pool` | Allocating from a customer-owned IP pool. |

> **Service-linked roles:** `aws_eip` creates **no** service-linked role. No `iam:CreateServiceLinkedRole` is required by this module.

---

## 📋 AWS Prerequisites

- **Service-linked roles:** None required for `aws_eip`.
- **Account opt-ins:** None for a standard Amazon-provided address. Advanced sources require prior provisioning:
 - **BYOIP** (`address` / `public_ipv4_pool`) — the BYOIP CIDR must already be provisioned and advertised to your account.
 - **IPAM** (`ipam_pool_id`) — an IPAM pool with an Amazon-provided or BYOIP public IPv4 CIDR provisioned to it must exist.
 - **CoIP / Outposts** (`customer_owned_ipv4_pool`) — an Outpost with a provisioned customer-owned IP pool.
 - **Edge** (`network_border_group`) — the Local Zone / Wavelength border group must be enabled for the account.
- **IGW dependency:** Associating an EIP within a VPC may require an Internet Gateway to exist first. When wiring to instances behind a VPC you create in the same plan, add an explicit `depends_on` to the IGW.
- **Region constraints:** None. EIPs are **regional** (not global) — there is no us-east-1 requirement. The module inherits the caller's provider region; it declares no `region` variable.
- **Service quotas:** Default **5 Elastic IP addresses per Region per account** (adjustable via Service Quotas). The allocation source pools (BYOIP/IPAM/CoIP) have their own size limits.
- **💲 Cost note:** Since **1 Feb 2024** AWS charges an hourly rate for **all** public IPv4 addresses, including EIPs — whether associated or idle. Release addresses you no longer need; this module's `destroy` calls `ReleaseAddress`.

---

## 🔌 Typical wiring

| This module emits | Wire into | Consumer |
|---|---|---|
| `allocation_id` | `aws_nat_gateway.allocation_id` | NAT gateway egress |
| `allocation_id` | `aws_eip_association.allocation_id` | Pre-existing / handed-out EIPs |
| `allocation_id` | `aws_lb` subnet mapping (`allocation_id`) | NLB static ingress |
| `public_ip` | `aws_route53_record` (A record) | Public DNS |
| `public_ip` | Partner allow-lists / firewall rules | External integrations |
| `instance` / `network_interface` (inputs) | `aws_instance.id` / `aws_network_interface.id` | Direct EC2 / ENI association |

> ⚠️ **Do not** set `instance` / `network_interface` for **NAT gateways or load balancers.** Pass `allocation_id` into those resources and let AWS own the association — otherwise you get `AuthFailure` errors or a perpetual diff.

---

## 🧠 Architecture Notes

**ID / ARN formats**

- `id` — the allocation id `eipalloc-0123456789abcdef0`. For a VPC EIP, `id == allocation_id`.
- `arn` — `arn:aws:ec2:<region>:<account-id>:elastic-ip/<allocation-id>`. Used by IAM/SCP conditions and AWS Config rules. **Most consumers reference `allocation_id`, not the ARN.**
- `association_id` — `eipassoc-...`; empty when the address is unassociated.

**Force-new / immutable fields** — changing any of these **releases and re-allocates** the address, yielding a **new `eipalloc-...` id and a new public IP**:

- `domain`
- `address`
- `public_ipv4_pool`
- `customer_owned_ipv4_pool`
- `ipam_pool_id`
- `network_border_group`

**Updatable in place** (re-associate the existing address, no new IP):

- `instance`
- `network_interface`
- `associate_with_private_ip`

**`tags` ↔ `tags_all` ↔ `default_tags`** — `var.tags` flows to `aws_eip.this.tags`. The computed `tags_all` output is the merge of resource tags over the provider's `default_tags`; **resource tags win on key conflict.** `default_tags` is the caller's provider-block concern and is never set inside this module. ⚠️ **Tags are only honored on VPC EIPs** (`domain = "vpc"`).

**Eventual consistency** — a newly allocated address may not be immediately resolvable in dependent describes; association to an instance can transiently fail before the instance/IGW is fully ready, then succeed on retry.

**Destroy ordering** — `destroy` issues `ReleaseAddress`. If the address still backs a NAT gateway that is mid-teardown, the release can contend; raise the `timeouts.delete` value (AWS default 3m) to ride out a slow disassociation. Always disassociate from instances/ENIs before release (the resource graph handles this for module-owned associations).

**Region** — EIPs are **regional**, not global; there is **no us-east-1 constraint**. The module inherits the provider region.

---

## 📚 Example Library (copy-paste)

<details>
<summary><b>1 · Minimal — standard, unassociated VPC EIP</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"
}
```
</details>

<details>
<summary><b>2 · With tags</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  tags = {
    Environment = "prod"
    Application = "edge-ingress"
    Owner       = "network-team"
  }
}
```

> `tags` merge with provider `default_tags`; resource tags win on key conflict. Inspect the result via the `tags_all` output. (Tags are honored only on VPC EIPs.)
</details>

<details>
<summary><b>3 · Encryption / customer-managed KMS — N/A for this resource</b></summary>

An Elastic IP is a public IPv4 address with **no data plane and no encryption surface**, so this module exposes **no `kms_key_arn` variable** — there is nothing to encrypt at rest. (The secure-by-default KMS pattern applies to stateful/data-bearing modules such as `terraform-aws-s3-bucket`, `terraform-aws-rds`, and `terraform-aws-kms`.) The secure posture this module enforces is **structural**: VPC domain, unassociated by default, Amazon-provided source. See **Design Principles** below.

```hcl
# No kms_key_arn here — intentionally. Encrypt the workload BEHIND the address
# (e.g. TLS on the listener / instance), not the address itself.
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"
  tags   = { Environment = "prod" }
}
```
</details>

<details>
<summary><b>4 · Associated with an EC2 instance</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  instance = aws_instance.bastion.id
  tags     = { Name = "bastion-eip" }
}
```
</details>

<details>
<summary><b>5 · Associated with a specific network interface (multi-ENI instance)</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  network_interface = aws_network_interface.public.id
  tags              = { Name = "appliance-public-eip" }
}
```

> Use `network_interface` (not `instance`) when the target instance has more than one ENI. The two are mutually exclusive — the module rejects setting both.
</details>

<details>
<summary><b>6 · Pin the EIP to a specific secondary private IP</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  network_interface         = aws_network_interface.public.id
  associate_with_private_ip = "10.0.1.25"
}
```

> `associate_with_private_ip` requires an association target — the module rejects it without `instance` or `network_interface`.
</details>

<details>
<summary><b>7 · NAT gateway EIP (AWS owns the association — recommended)</b></summary>

```hcl
module "nat_eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"
  tags   = { Name = "nat-eip-az-a" }
}

resource "aws_nat_gateway" "this" {
  allocation_id = module.nat_eip.allocation_id # NOT instance/network_interface
  subnet_id     = module.vpc.public_subnet_ids["az-a"]
}
```
</details>

<details>
<summary><b>8 · BYOIP — recover a specific address from your pool</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  address = "203.0.113.17" # FORCE-NEW; from a provisioned BYOIP CIDR
  tags    = { Name = "byoip-fixed" }
}
```
</details>

<details>
<summary><b>9 · BYOIP — allocate from a named pool</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  public_ipv4_pool = "ipv4pool-ec2-0a1b2c3d4e5f6a7b8" # FORCE-NEW
}
```

> `address` and `public_ipv4_pool` are mutually exclusive — the module rejects both (the API silently ignores `public_ipv4_pool` when `address` is set).
</details>

<details>
<summary><b>10 · IPAM-managed allocation (centralized public-IPv4 governance)</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  ipam_pool_id = "ipam-pool-0123456789abcdef0" # FORCE-NEW
  tags         = { Governance = "ipam" }
}
```
</details>

<details>
<summary><b>11 · Outposts — customer-owned IP (CoIP) pool</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  customer_owned_ipv4_pool = "ipv4pool-coip-0a1b2c3d4e5f6a7b8" # FORCE-NEW
}
```
</details>

<details>
<summary><b>12 · Edge — pin to a Local Zone / Wavelength border group</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  network_border_group = "us-west-2-lax-1" # FORCE-NEW
}
```
</details>

<details>
<summary><b>13 · Custom timeouts (slow NAT teardown)</b></summary>

```hcl
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  timeouts = {
    delete = "10m" # ride out a slow disassociation; AWS default is 3m
  }
}
```
</details>

<details>
<summary><b>14 · Secure-by-default opt-out — associate at allocation (EXCEPTION)</b></summary>

The secure structural default is **unassociated**. Associating directly at allocation is a deliberate opt-out — document the exception in your change record.

```hcl
# EXCEPTION: address attaches to a target the moment it is allocated.
module "eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"

  instance = aws_instance.public_endpoint.id # opt-out of "unassociated by default"
  tags     = { Exception = "direct-association-approved" }
}
```

> There is no `domain = "standard"` opt-out worth taking — EC2-Classic was retired in 2022. The validation permits `"standard"` only so legacy state can be described.
</details>

<details>
<summary><b>15 · Cross-module wiring — VPC + EIP + NAT + DNS (end-to-end)</b></summary>

```hcl
module "vpc" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc?ref=v1.0.0"
  #... vpc inputs...
}

module "nat_eip" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-elastic-ip?ref=v1.0.0"
  tags   = { Name = "nat-eip-az-a", Environment = "prod" }
}

resource "aws_nat_gateway" "this" {
  allocation_id = module.nat_eip.allocation_id
  subnet_id     = module.vpc.public_subnet_ids["az-a"]
  depends_on    = [module.vpc] # ensure IGW exists first
}

resource "aws_route53_record" "egress_ip" {
  zone_id = module.dns.zone_id
  name    = "egress.example.com"
  type    = "A"
  ttl     = 300
  records = [module.nat_eip.public_ip]
}
```

> **No `kms_key_arn` wiring** — an EIP has no encryption surface. Wire `kms_key_arn` from `terraform-aws-kms` into the data-bearing modules behind the address (RDS, S3, EFS), not into the address itself.
</details>

---

## 📥 Inputs (high-level)

| Name | Type | Default | Description |
|---|---|---|---|
| `domain` | `string` | `"vpc"` | EIP domain. **FORCE-NEW.** Only `"vpc"` is supported; `"standard"` is legacy-only. |
| `address` | `string` | `null` | Specific BYOIP address to recover. **FORCE-NEW.** Mutually exclusive with `public_ipv4_pool`. |
| `public_ipv4_pool` | `string` | `null` | `"amazon"` or a BYOIP pool id. **FORCE-NEW.** VPC-only. |
| `customer_owned_ipv4_pool` | `string` | `null` | CoIP pool id (Outposts). **FORCE-NEW.** |
| `ipam_pool_id` | `string` | `null` | IPAM pool id as the allocation source. **FORCE-NEW.** |
| `network_border_group` | `string` | `null` | Local Zone / Wavelength border group. **FORCE-NEW.** |
| `instance` | `string` | `null` | EC2 instance id to associate. In-place. Mutually exclusive with `network_interface`. |
| `network_interface` | `string` | `null` | ENI id to associate. In-place. Mutually exclusive with `instance`. |
| `associate_with_private_ip` | `string` | `null` | Private IP on the target to bind to. Requires an association target. |
| `tags` | `map(string)` | `{}` | Tags (VPC EIPs only); merge with `default_tags`, resource tags win. |
| `timeouts` | `object` | `{}` | `read` / `update` / `delete` operation timeouts. No create timeout. |

> Full schema, validations, and FORCE-NEW notes live in `variables.tf`.

---

## 🧾 Outputs

| Output | Description |
|---|---|
| `id` | Allocation id (`eipalloc-...`). For a VPC EIP equals `allocation_id`. |
| `arn` | EIP ARN (`arn:aws:ec2:<region>:<account>:elastic-ip/<allocation-id>`). |
| `allocation_id` | Allocation id — wire into NAT gateway / `aws_eip_association` / LB subnet mappings. |
| `public_ip` | Allocated public IPv4 address — for DNS, allow-lists, partner whitelists. |
| `public_dns` | Public DNS name (VPC EIPs with DNS hostnames enabled). |
| `private_ip` | Bound private IPv4 address (if associated in a VPC). |
| `private_dns` | Private DNS name (if in a VPC). |
| `ptr_record` | Reverse DNS (PTR) record, if configured. |
| `carrier_ip` | Carrier IP (Wavelength); empty otherwise. |
| `customer_owned_ip` | Customer-owned IP (CoIP/Outposts); empty otherwise. |
| `association_id` | Association id (`eipassoc-...`); empty when unassociated. |
| `domain` | The EIP domain (`"vpc"`). |
| `tags_all` | All tags incl. inherited `default_tags` (resource tags win). |

---

## 🧱 Design Principles

EIPs have **no encryption, no public-access-block, and no data-plane logging surface** — so the secure-by-default posture here is **structural**, not cryptographic. Each default below is the safe choice; the opt-out is explicit.

| Posture | Default | Opt-out |
|---|---|---|
| **VPC domain** (modern, taggable) | `domain = "vpc"` | Set `domain = "standard"` — *not recommended; EC2-Classic retired 2022, permitted only to describe legacy state*. |
| **Unassociated allocation** (no silent attach) | `instance` / `network_interface` = `null` | Set `instance` **or** `network_interface` to associate (Example 14). |
| **Amazon-provided source** (no surprise pool charges) | `address` / `*_pool` / `ipam_pool_id` = `null` | Set the relevant BYOIP / IPAM / CoIP source (Examples 8–11). |
| **Default region border group** | `network_border_group = null` | Set a Local Zone / Wavelength group (Example 12). |
| **Mutual-exclusion guards** | enforced via `validation {}` | none — these prevent undefined AWS API behavior by design. |
| **Encryption at rest** | N/A — no encryption surface | none (encrypt the workload behind the address instead). |

Additional principles:

- **Single resource named `this`** — exactly four files; no `provider {}` block; no credential or `region` variable.
- **FORCE-NEW fields flagged** in every variable description so callers know which changes reallocate the address (new IP).
- **Primary outputs `id` + `arn`**, plus `allocation_id`/`public_ip` (the real cross-resource references) and `tags_all`.

---

## 🚀 Runbook

```powershell
cd C:\GitHubCode\newawsmodules\terraform-aws-elastic-ip

terraform init -backend=false
terraform validate
terraform fmt -check
```

> `plan` / `apply` require valid AWS credentials (profile / SSO / OIDC) and a configured provider region. This module declares only `required_providers` and inherits the caller's provider.

---

## 🔍 Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `AuthFailure` / perpetual diff on a NAT gateway or LB EIP | `instance` / `network_interface` set for a NAT/LB EIP | Remove them; pass `allocation_id` into the NAT gateway / LB and let AWS own the association. |
| Tag drift on every plan | Same key in both provider `default_tags` and module `tags` | Resource tags win — remove the duplicate from one side; inspect `tags_all`. |
| Tags silently ignored | `domain = "standard"` | Tags are honored only on VPC EIPs — use `domain = "vpc"`. |
| `AddressLimitExceeded` | Hit the 5-EIP-per-Region quota | Request a Service Quotas increase, or release unused addresses. |
| `apply` fails `UnauthorizedOperation` / `AccessDenied` | Missing IAM action (e.g. `ec2:AllocateAddress`, `ec2:AssociateAddress`) | Grant the least-privilege action from **Required IAM Permissions**; don't broaden to `*`. |
| `InvalidParameterCombination` on `public_ipv4_pool` | Set together with `address` | The module's validation blocks this — set one, not both. |
| Destroy hangs releasing the address | NAT gateway still tearing down | Raise `timeouts.delete`; ensure the NAT gateway is destroyed first. |
| Unexpected IPv4 charges | Idle/associated EIPs billed since 1 Feb 2024 | Release addresses you no longer need (module `destroy` calls `ReleaseAddress`). |
| New public IP after a benign-looking change | Edited a FORCE-NEW field (`domain`, `*_pool`, `ipam_pool_id`, `network_border_group`) | Expected — those reallocate the address. Use a fresh module instance to avoid IP churn. |

---

## 🔗 Related Docs

- [Terraform `aws_eip` resource](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip)
- [Terraform `aws_eip_association` resource](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip_association)
- [AWS — Elastic IP addresses](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/elastic-ip-addresses-eip.html)
- [AWS — `AllocateAddress` API](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_AllocateAddress.html)
- Sibling modules: `terraform-aws-vpc`, `terraform-aws-network-interface`, `terraform-aws-lb`, `terraform-aws-route53-zone`

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
