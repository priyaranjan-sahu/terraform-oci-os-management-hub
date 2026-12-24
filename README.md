<div align="center">

# Terraform OCI OS Management Hub

**Provision, register, group, and patch Oracle Linux 8 and 9 instances with OCI OS Management Hub — end to end in Terraform.**

[![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.5-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![OCI Provider](https://img.shields.io/badge/OCI%20Provider-%E2%89%A58.0-F80000?logo=oracle&logoColor=white)](https://registry.terraform.io/providers/oracle/oci/latest)
[![Oracle Linux](https://img.shields.io/badge/Oracle%20Linux-8%20%7C%209-C74634?logo=oracle&logoColor=white)](https://www.oracle.com/linux/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

</div>

---

## Overview

This project is a reusable Terraform module (`blueprint/`) and example environment (`envs/dev/`) for managing Oracle Linux patching with [OCI OS Management Hub (OSMH)](https://docs.oracle.com/en-us/iaas/osmh/doc/index.htm). It handles the full lifecycle: IAM permissions, registration profile, instance registration, managed instance groups, recurring patch jobs, and email notifications.

It is designed to be safe to clone and run in any OCI tenancy:

- No real OCIDs, emails, or credentials are stored in the repository.
- Only an example `.tfvars` file is committed; real variable files, state, plans, and keys are ignored.
- Values are validated with Terraform variable validation rules.
- Both Oracle Linux 8 and Oracle Linux 9 can be managed side by side.

## Features

- **Complete OSMH setup** — creates the dynamic group, IAM policy, registration profile, managed instance group, scheduled patch job, and optional ONS email notifications.
- **Automatic vendor software source discovery** — finds `SELECTED` and `ACTIVE` Oracle Linux vendor sources matching the OS family and architecture.
- **Optional auto-registration** — bundled PowerShell and Bash scripts enable the Oracle Cloud Agent `OS Management Hub Agent` plugin, wait for instances to register, and attach the profile.
- **Multi-OS ready** — run separate module instances for OL8 and OL9 with unique names, profiles, groups, and schedules.
- **Flexible scheduling** — weekly or monthly jobs, `UPDATE_ALL` or `UPDATE_SECURITY`, with configurable retries and reboot timeout.
- **CI/CD workflow included** — GitHub Actions workflow for `terraform plan` on PRs and `terraform apply` on `main`.

## Architecture

```mermaid
flowchart TD
    A[Terraform Apply] --> B[IAM Dynamic Group + Policy]
    B --> C[Discover Vendor Software Sources]
    C --> D[Registration Profile]
    D --> E[Discover RUNNING Compute Instances]
    E --> F{enable_auto_registration?}
    F -- true --> G[Run registration script]
    G --> G1[Enable OSMH Agent plugin]
    G1 --> G2[Wait for managed instances]
    G2 --> G3[Attach registration profile]
    F -- false --> H[Manual registration in OCI Console]
    G3 --> I[Query Registered Managed Instances]
    H --> I
    I --> J[Managed Instance Group]
    J --> K[Scheduled Patch Job]
    J --> L[ONS Topic + Email Subscription]
```

## What Gets Created

| Resource | Purpose | Conditional |
| --- | --- | --- |
| `oci_identity_dynamic_group` | Dynamic group matching running instances in the target compartment (or use an existing group). | `enable_iam = true` and `existing_dynamic_group_name = ""` |
| `oci_identity_policy` | Grants OSMH agent permissions and administrator access to OSMH resources. | `enable_iam = true` |
| `oci_os_management_hub_profile` | `SOFTWARESOURCE` registration profile for the OS family. | Always |
| `oci_os_management_hub_managed_instance_group` | Groups registered OSMH managed instances and attaches software sources. | Always |
| `oci_os_management_hub_scheduled_job` | Recurring patching job targeting the managed instance group. | `enable_scheduled_job = true` |
| `oci_ons_notification_topic` | Notification topic for OSMH events. | `enable_notifications = true` |
| `oci_ons_subscription` | Email subscription for notifications. | `enable_notifications = true` and `notification_email != ""` |
| `null_resource` + registration script | Enables the OCA plugin and attaches the profile during apply. | `enable_auto_registration = true` |

## Repository Layout

```text
.
├── blueprint/                       # Reusable OSMH Terraform module
│   ├── main.tf                      # IAM, discovery, profile, group, job, notifications
│   ├── variables.tf                 # Inputs with validation
│   ├── outputs.tf                   # Resource IDs and discovered values
│   └── .terraform.lock.hcl
├── envs/dev/                        # Multi-OS example environment (OL8 + OL9)
│   ├── main.tf
│   ├── variables.tf
│   ├── terraform.tfvars.example     # Copy to terraform.tfvars and edit
│   └── .terraform.lock.hcl
├── scripts/
│   ├── register_instances.ps1       # Windows / PowerShell registration script
│   └── register_instances.sh        # Linux / macOS registration script (requires jq)
├── .github/workflows/terraform.yml  # CI/CD: validate, plan, apply
├── CONSOLE_SETUP.md                 # Manual OCI Console walkthrough
├── LICENSE
└── README.md
```

## Prerequisites

- **Terraform `>= 1.5.0`** (the included CI workflow uses Terraform `1.7.0`).
- **OCI provider `~> 8.0`** — installed automatically by `terraform init`.
- **OCI CLI** installed and authenticated (`oci setup config`) when `enable_auto_registration = true`.
- **jq** when using `scripts/register_instances.sh`.
- OCI credentials with permissions to manage Compute instances, IAM, ONS, and OS Management Hub.
- Vendor software sources must be **Selected** and **Active** in the tenancy. See [CONSOLE_SETUP.md](CONSOLE_SETUP.md) if you need to enable them.
- Private subnet instances need a route to OCI services (for example, a Service Gateway or NAT Gateway) so the Oracle Cloud Agent can download its plugin manifest.

## Quick Start

1. Configure OCI credentials (skip if already done):

   ```bash
   oci setup config
   ```

2. Create your environment variable file from the example:

   ```bash
   cd envs/dev
   cp terraform.tfvars.example terraform.tfvars
   ```

3. Edit `envs/dev/terraform.tfvars` and set at least:

   - `tenancy_ocid` — your OCI tenancy OCID
   - `compartment_id` — compartment where OSMH resources will be created
   - `time_next_execution` — a future RFC 3339 timestamp (for example `2030-01-01T02:00:00Z`)
   - `notification_email` — email for ONS notifications (you will confirm the subscription in OCI)
   - `is_windows_runner` — `false` on Linux/macOS, `true` on Windows

4. Initialize, review, and apply:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

> **Tip:** To target only specific servers, set `instance_ids` or `instance_compartment_id`.  
> Set `enable_auto_registration = false` to keep registration manual via [CONSOLE_SETUP.md](CONSOLE_SETUP.md).

## Configuration

### Module Inputs (`blueprint/variables.tf`)

| Variable | Description | Type | Default |
| --- | --- | --- | --- |
| `region` | OCI region. | `string` | `us-ashburn-1` |
| `compartment_id` | Compartment OCID for OSMH resources. | `string` | required |
| `tenancy_ocid` | Tenancy OCID used for IAM and vendor source discovery. | `string` | `""` |
| `environment` | Environment prefix (`dev`, `stg`, `prd`). | `string` | `dev` |
| `resource_suffix` | Optional suffix for resource names to avoid collisions (for example `-OL8`). | `string` | `""` |
| `enable_iam` | Create IAM dynamic group/policy resources. | `bool` | `true` |
| `existing_dynamic_group_name` | Use an existing dynamic group instead of creating one. | `string` | `""` |
| `osmh_admin_group_name` | IAM group that administers OSMH. | `string` | `Administrators` |
| `is_default_profile` | Make the registration profile the default for matching instances. | `bool` | `false` |
| `instance_ids` | Explicit compute instance OCIDs to target. Empty targets all RUNNING instances in the compartment. | `list(string)` | `[]` |
| `instance_compartment_id` | Compartment containing the instances to manage. Defaults to `compartment_id`. | `string` | `""` |
| `enable_auto_registration` | Run the registration script during `terraform apply`. | `bool` | `false` |
| `is_windows_runner` | Use PowerShell (`true`) or Bash (`false`) for auto-registration. | `bool` | `true` |
| `os_family` | Oracle Linux family: `ORACLE_LINUX_8` or `ORACLE_LINUX_9`. | `string` | `ORACLE_LINUX_9` |
| `arch_type` | CPU architecture: `X86_64` or `AARCH64`. | `string` | `X86_64` |
| `software_source_ids` | Explicit software source OCIDs. Empty means auto-discover vendor sources. | `list(string)` | `[]` |
| `os_version_filter` | Optional filter on vendor source display names (for example `8` or `9`). | `string` | `""` |
| `enable_scheduled_job` | Create the recurring patch job. | `bool` | `true` |
| `update_type` | Patch operation: `ALL` or `SECURITY`. | `string` | `ALL` |
| `frequency` | Schedule frequency: `WEEKLY` or `MONTHLY`. | `string` | `WEEKLY` |
| `schedule_day` | Day for weekly schedules: `MO`, `TU`, `WE`, `TH`, `FR`, `SA`, `SU`. | `string` | `SU` |
| `time_next_execution` | Next run time in RFC 3339 format. | `string` | required |
| `reboot_timeout_in_mins` | Reboot timeout for patch operations. | `number` | `30` |
| `retry_intervals` | Retry intervals in minutes. | `list(number)` | `[5, 10, 15]` |
| `enable_notifications` | Create the ONS topic and email subscription. | `bool` | `true` |
| `notification_email` | Email address for notifications. | `string` | `""` |
| `freeform_tags` | Freeform tags applied to created resources. | `map(string)` | `{}` |

### Environment Inputs (`envs/dev/variables.tf`)

The example environment exposes `region`, `tenancy_ocid`, `compartment_id`, `time_next_execution`, `notification_email`, `software_source_ids_ol8`, `software_source_ids_ol9`, `environment`, `instance_compartment_id`, `instance_ids`, `enable_iam`, `arch_type`, `enable_auto_registration`, `is_windows_runner`, and `existing_dynamic_group_name`.

### Module Outputs (`blueprint/outputs.tf`)

| Output | Description |
| --- | --- |
| `dynamic_group_id`, `dynamic_group_name` | Created or existing dynamic group details. |
| `policy_id`, `policy_name` | Created IAM policy details. |
| `profile_id`, `profile_name` | Registration profile details. |
| `group_id`, `group_name` | Managed instance group details. |
| `job_id`, `job_name` | Scheduled patch job details. |
| `notification_topic_id`, `notification_topic_name` | ONS topic details. |
| `email_subscription_id` | ONS email subscription OCID. |
| `effective_software_source_ids` | Software sources attached to the profile and group. |
| `auto_discovered_source_ids`, `auto_discovered_source_count` | Auto-discovered vendor sources. |
| `discovered_instance_ids`, `instance_ids` | Compute instances found or explicitly provided. |
| `registered_osmh_instance_ids`, `registered_osmh_instance_count` | Registered OSMH managed instances. |

## How Registration Works

When `enable_auto_registration = true`, Terraform runs the bundled registration script during apply:

1. **Discover instances** — uses `instance_ids` if provided; otherwise lists `RUNNING` compute instances in `instance_compartment_id` (or `compartment_id`).
2. **Enable the plugin** — checks each instance's Oracle Cloud Agent plugin list for `OS Management Hub Agent` and enables it if it is not already running/enabled.
3. **Wait for registration** — polls for OSMH managed instances for up to 10 minutes.
4. **Attach profile** — attaches the module's registration profile to the registered managed instances.

Terraform then queries managed instances for the OS family and creates or updates the managed instance group with their OSMH managed instance OCIDs. Newly registered instances are picked up on the next `terraform apply`.

> **Important:** Auto-registration enables the plugin on **all matching instances** in the target compartment. Use `instance_ids` or a dedicated `instance_compartment_id` to limit its scope.

## Multi-OS Example

`envs/dev/main.tf` instantiates the module twice:

| Module | Suffix | OS Family | IAM | Notifications | Schedule |
| --- | --- | --- | --- | --- | --- |
| `osmh_ol8` | `-OL8` | `ORACLE_LINUX_8` | Controlled by `enable_iam` | Enabled | Weekly, Monday |
| `osmh_ol9` | `-OL9` | `ORACLE_LINUX_9` | Disabled (shared from OL8) | Disabled (shares OL8 topic) | Weekly, Wednesday |

You can add more module instances with different suffixes and OS families.

## CI/CD

The GitHub Actions workflow in `.github/workflows/terraform.yml` runs:

- **`terraform-plan`** — on pushes to `main`/`develop`, pull requests to `main`, and manual dispatch. Runs `terraform init`, `terraform validate`, and `terraform plan`, then comments the plan on pull requests.
- **`terraform-apply`** — on pushes to `main`, gated by the `production` GitHub environment. Runs `terraform init` and `terraform apply -auto-approve`.

Configure these repository secrets before relying on CI:

| Secret | Description |
| --- | --- |
| `OCI_PRIVATE_KEY` | OCI API signing private key (PEM contents). |
| `OCI_USER_OCID` | OCI user OCID. |
| `OCI_FINGERPRINT` | API key fingerprint. |
| `OCI_TENANCY_OCID` | Tenancy OCID. |
| `OCI_REGION` | OCI region. |
| `OCI_COMPARTMENT_ID` | Target compartment OCID. |
| `OCI_NOTIFICATION_EMAIL` | Notification email address. |
| `OCI_TIME_NEXT_EXECUTION` | Future RFC 3339 timestamp. |

> For team or production use, configure a remote Terraform backend (for example OCI Object Storage) so CI and local runs share state. Never commit state, plans, or real variable files.

## Security & Repository Hygiene

- **No secrets in Git.** `.gitignore` excludes `*.tfvars`, `*.tfvars.json`, `*.tfstate*`, `*.tfplan`, `.terraform/`, `.oci/`, `*.pem`, `*.key`, and `.env*`. Only `terraform.tfvars.example` is committed.
- **Placeholder values only.** The repository uses example OCIDs and `example.com` emails; replace them in your local `terraform.tfvars`.
- **Least privilege.** Use dedicated OCI credentials for Terraform/CI with only the permissions needed for Compute, IAM, ONS, and OS Management Hub.
- **Protect credentials.** Keep API keys out of shell history and source control; prefer OCI Cloud Shell or GitHub encrypted secrets.
- **Confirm subscriptions.** ONS email subscriptions must be confirmed in OCI before notifications are delivered.
- **Review plans.** Always inspect `terraform plan` output before applying, especially changes involving IAM or instance registration.

## Verification

After applying, verify resources with the OCI CLI:

```bash
# List managed instances
oci os-management-hub managed-instance list --compartment-id <compartment-ocid>

# List managed instance groups
oci os-management-hub managed-instance-group list --compartment-id <compartment-ocid>

# List scheduled jobs
oci os-management-hub scheduled-job list --compartment-id <compartment-ocid>
```

Or open the OCI Console:

**Observability & Management > OS Management Hub > Instances**

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `No RUNNING instances found` | Wrong `instance_compartment_id`, or instances are not running. | Confirm the compartment and instance state. |
| `OSMH plugin not found` | Oracle Cloud Agent is older than 1.40. | Update Oracle Cloud Agent on the instance. |
| Instance stuck pending registration | Missing IAM policy statements or no network path to OCI services. | Verify policy includes `use osms-managed-instances` and `use osmh-family`; add a Service Gateway or NAT Gateway. |
| Scheduled job rejected | `time_next_execution` is in the past or not RFC 3339. | Set a future timestamp such as `2030-01-01T02:00:00Z`. |
| Windows `local-exec` failure | Wrong `is_windows_runner` value. | Set `true` on Windows, `false` on Linux/macOS. |
| Bash registration fails on `jq` | `jq` is not installed. | Install `jq` or use manual setup. |
| CI plan/apply fails | Repository secrets missing or invalid. | Add the secrets listed in [CI/CD](#cicd). |

## Manual Console Setup

Prefer a click-through walkthrough or need to enable vendor software sources manually? Follow [CONSOLE_SETUP.md](CONSOLE_SETUP.md).

## Contributing

1. Fork the repository and create a feature branch.
2. Make changes and run `terraform fmt -recursive` and `terraform validate` in `envs/dev`.
3. Keep all credentials, OCIDs, and personal emails out of commits.
4. Open a pull request describing the change.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
