<div align="center">

# Terraform OCI OS Management Hub

**Provision, register, group, and patch Oracle Linux 8 and 9 instances with OCI OS Management Hub — end to end in Terraform.**

[![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.12-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![OCI Provider](https://img.shields.io/badge/OCI%20Provider-%E2%89%A510.0-F80000?logo=oracle&logoColor=white)](https://registry.terraform.io/providers/oracle/oci/latest)
[![Oracle Linux](https://img.shields.io/badge/Oracle%20Linux-8%20%7C%209-C74634?logo=oracle&logoColor=white)](https://www.oracle.com/linux/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

</div>

---

## Overview

This project is a reusable Terraform module (`blueprint/`) and example environment (`envs/dev/`) for managing Oracle Linux patching with [OCI OS Management Hub (OSMH)](https://docs.oracle.com/en-us/iaas/osmh/doc/index.htm). It handles the lifecycle: IAM permissions, registration profile, optional instance registration, managed instance groups, recurring patch jobs, and email notifications.

It is designed to be safe to clone, review, and adapt in any OCI tenancy:

- No real OCIDs, emails, or credentials are stored in the repository.
- Only example variable and backend files are committed; real variable files, state, plans, backend files, and keys are ignored.
- Inputs are validated with Terraform validation rules and resource preconditions.
- Both Oracle Linux 8 and Oracle Linux 9 can be managed side by side.
- Module behavior can be tested offline with mocked OCI providers — no OCI tenancy is required to validate the configuration.

## Features

- **Complete OSMH setup** — creates the IAM dynamic group, policy, registration profile, managed instance group, scheduled patch job, and optional ONS email notifications.
- **Current OCI policy syntax** — uses the official `{OSMH_MANAGED_INSTANCE_ACCESS}` policy statement and supports non-default identity domains.
- **Automatic vendor software source discovery** — finds `SELECTED` and `ACTIVE` Oracle Linux vendor sources matching the OS family and architecture.
- **Safer auto-registration** — registration runs only when targets, profile, or bundled scripts change (not on every apply), filters by target instance names, and fails visibly when registration is incomplete.
- **Multi-OS ready** — run separate module instances for OL8 and OL9 with unique names, profiles, groups, and schedules.
- **Flexible scheduling** — weekly (`BYDAY`) or monthly (`BYMONTHDAY`) jobs, `UPDATE_ALL` or `UPDATE_SECURITY`, with configurable retries and reboot timeout.
- **Remote-state-ready CI/CD** — GitHub Actions validates formatting and tests offline, then plans with the OCI native state backend, stores the plan artifact, comments on PRs, and applies the reviewed plan behind a `production` environment approval.

## Architecture

```mermaid
flowchart TD
    A[Terraform Apply] --> B[IAM Dynamic Group + Policy]
    B --> C[Discover Vendor Software Sources]
    C --> D[Registration Profile]
    D --> E{Terraform Data Source: RUNNING Compute Instances}
    E --> F{enable_auto_registration?}
    F -- true --> G[Run registration script]
    G --> G1[Enable OSMH Agent plugin]
    G1 --> G2[Wait for target managed instances]
    G2 --> G3[Attach registration profile]
    F -- false --> H[Manual registration in OCI Console]
    G3 --> I[Query OSMH Managed Instances for this Profile]
    H --> I
    I --> J[Managed Instance Group]
    J --> K[Scheduled Patch Job]
    J --> L[ONS Topic + Email Subscription]
```

## What Gets Created

| Resource | Purpose | Conditional |
| --- | --- | --- |
| `oci_identity_dynamic_group` | Dynamic group matching instances in the target compartment, or uses an existing group. | `enable_iam = true` and `existing_dynamic_group_name = ""` |
| `oci_identity_policy` | Official OSMH agent access policy plus administrator group access. | `enable_iam = true` |
| `oci_os_management_hub_profile` | `SOFTWARESOURCE` registration profile for the OS family. | Always |
| `oci_os_management_hub_managed_instance_group` | Groups managed instances registered to this profile and attaches software sources. | Always |
| `oci_os_management_hub_scheduled_job` | Recurring patching job targeting the managed instance group. | `enable_scheduled_job = true` |
| `oci_ons_notification_topic` | Notification topic for OSMH events. | `enable_notifications = true` |
| `oci_ons_subscription` | Email subscription for notifications. | `enable_notifications = true` and `notification_email != ""` |
| `terraform_data` + registration script | Enables the OCA plugin and attaches the profile during apply. | `enable_auto_registration = true` |

## Repository Layout

```text
.
├── blueprint/                          # Reusable OSMH Terraform module
│   ├── main.tf                         # IAM, discovery, profile, group, job, notifications
│   ├── variables.tf                    # Inputs with validation
│   ├── outputs.tf                      # Resource IDs and discovered values
│   ├── scripts/
│   │   ├── register_instances.ps1      # Windows / PowerShell registration script
│   │   └── register_instances.sh       # Linux / macOS registration script (requires jq)
│   └── tests/
│       └── plan.tftest.hcl             # Offline mocked-provider tests
├── envs/dev/                           # Multi-OS example environment (OL8 + OL9)
│   ├── backend.tf                      # Partial OCI Object Storage backend config
│   ├── backend.hcl.example             # Copy to backend.hcl and edit
│   ├── main.tf
│   ├── variables.tf
│   ├── terraform.tfvars.example        # Copy to terraform.tfvars and edit
│   └── .terraform.lock.hcl
├── .github/workflows/terraform.yml     # Offline checks + plan/apply pipeline
├── CONSOLE_SETUP.md                    # Manual OCI Console walkthrough
├── CONTRIBUTING.md
├── SECURITY.md
├── LICENSE
└── README.md
```

## Prerequisites

- **Terraform `>= 1.12.0`** — required for the native OCI state backend. The CI workflow uses Terraform `1.17.3`.
- **OCI provider `~> 10.1`** — installed automatically by `terraform init`.
- **OCI Object Storage bucket** for remote Terraform state. Enable bucket versioning and restrict access to the state bucket.
- **OCI credentials** with permissions to manage Compute instances, IAM, ONS, Object Storage state, and OS Management Hub resources.
- **OCI CLI** installed and authenticated (`oci setup config`) when `enable_auto_registration = true`.
- **jq** when using `blueprint/scripts/register_instances.sh`.
- Vendor software sources must be **Selected** and **Active** in the tenancy. See [CONSOLE_SETUP.md](CONSOLE_SETUP.md) if you need to enable them.
- Private subnet instances need a route to OCI services (for example, a Service Gateway or NAT Gateway) so the Oracle Cloud Agent can download its plugin manifest.

## Quick Start

1. Configure OCI credentials (skip if already done):

   ```bash
   oci setup config
   ```

2. Configure the remote state backend:

   ```bash
   cd envs/dev
   cp backend.hcl.example backend.hcl
   ```

   Edit `backend.hcl` with your state bucket, Object Storage namespace, and region.

3. Create your local variable file from the example:

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

4. Edit `envs/dev/terraform.tfvars` and set at least:

   - `tenancy_ocid` — your OCI tenancy OCID
   - `compartment_id` — compartment where OSMH resources will be created
   - `time_next_execution` — a future RFC 3339 timestamp (for example `2030-01-01T02:00:00Z`)
   - `notification_email` — email for ONS notifications (you must confirm the subscription in OCI)
   - `is_windows_runner` — `true` on Windows, `false` on Linux/macOS

5. Initialize, review, and apply:

   ```bash
   terraform init -backend-config=backend.hcl
   terraform validate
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
| `identity_domain_name` | Identity domain used in IAM policy subjects. | `string` | `Default` |
| `osmh_admin_group_name` | IAM group that administers OSMH. | `string` | `Administrators` |
| `is_default_profile` | Make the registration profile the default for matching instances. | `bool` | `false` |
| `instance_ids` | Explicit compute instance OCIDs to target. Empty targets all RUNNING instances in the instance compartment. | `list(string)` | `[]` |
| `instance_compartment_id` | Compartment containing the instances to manage. Defaults to `compartment_id`. | `string` | `""` |
| `enable_auto_registration` | Run the registration script during `terraform apply`. | `bool` | `false` |
| `is_windows_runner` | Use PowerShell (`true`) or Bash (`false`) for auto-registration. | `bool` | `false` |
| `os_family` | Oracle Linux family: `ORACLE_LINUX_8` or `ORACLE_LINUX_9`. | `string` | `ORACLE_LINUX_9` |
| `arch_type` | CPU architecture: `X86_64` or `AARCH64`. | `string` | `X86_64` |
| `software_source_ids` | Explicit software source OCIDs. Empty means auto-discover vendor sources. | `list(string)` | `[]` |
| `os_version_filter` | Optional filter on vendor source display names (for example `8` or `9`). | `string` | `""` |
| `enable_scheduled_job` | Create the recurring patch job. | `bool` | `true` |
| `update_type` | Patch operation: `ALL` or `SECURITY`. | `string` | `ALL` |
| `frequency` | Schedule frequency: `WEEKLY` or `MONTHLY`. | `string` | `WEEKLY` |
| `schedule_day` | Day for weekly schedules: `MO`, `TU`, `WE`, `TH`, `FR`, `SA`, `SU`. | `string` | `SU` |
| `schedule_month_day` | Day of month (`1`-`31`) for monthly schedules. | `number` | `1` |
| `time_next_execution` | Next run time in RFC 3339 format. | `string` | required |
| `reboot_timeout_in_mins` | Reboot timeout for patch operations. | `number` | `30` |
| `retry_intervals` | Retry intervals in minutes. | `list(number)` | `[5, 10, 15]` |
| `enable_notifications` | Create the ONS topic and email subscription. | `bool` | `true` |
| `notification_email` | Email address for notifications. | `string` | `""` |
| `freeform_tags` | Freeform tags applied to created resources. | `map(string)` | `{}` |

### Environment Inputs (`envs/dev/variables.tf`)

The example environment exposes `region`, `tenancy_ocid`, `compartment_id`, `time_next_execution`, `notification_email`, `software_source_ids_ol8`, `software_source_ids_ol9`, `environment`, `instance_compartment_id`, `instance_ids`, `enable_iam`, `arch_type`, `enable_auto_registration`, `is_windows_runner`, `existing_dynamic_group_name`, `identity_domain_name`, and `osmh_admin_group_name`.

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
| `registered_osmh_instance_ids`, `registered_osmh_instance_count` | Managed instances registered to this module's profile. |

## How Registration Works

When `enable_auto_registration = true`, Terraform runs the bundled registration script during apply using `terraform_data`:

1. **Discover instances** — uses `instance_ids` if provided; otherwise Terraform lists `RUNNING` compute instances in `instance_compartment_id` (or `compartment_id`).
2. **Enable the plugin** — checks each target instance's Oracle Cloud Agent plugin list for `OS Management Hub Agent` and enables it if it is not already running/enabled.
3. **Wait for registration** — polls for managed-instance records matching the target instance display names for up to 10 minutes.
4. **Attach profile** — attaches the module's registration profile only to matching target instances.
5. **Query managed instances** — Terraform queries OSMH managed instances filtered by this module's profile and includes them in the managed instance group.

Registration is triggered by changes to the profile, target instances, region/OS settings, or script contents — not by `timestamp()`. An unchanged configuration does not re-run the script on every apply.

> **Important:** The IAM dynamic group covers the target compartment. Use a dedicated `instance_compartment_id`, or manage the IAM resources separately and pass `existing_dynamic_group_name`, to limit IAM scope. Auto-registration itself targets only the selected `instance_ids` or the discovered RUNNING instances.

## Testing Without OCI Credentials

Run the same checks that the offline CI job runs:

```bash
terraform fmt -check -recursive

terraform -chdir=blueprint init -backend=false
terraform -chdir=blueprint validate
terraform -chdir=blueprint test

terraform -chdir=envs/dev init -backend=false -lockfile=readonly
terraform -chdir=envs/dev validate
```

`terraform test` uses mocked OCI provider responses and does not call OCI APIs or require credentials. It covers weekly/monthly scheduling, software source discovery, instance discovery, explicit instance targeting, IAM policy statements, and input validation failures.

`terraform validate` confirms configuration and provider schema correctness only. It does not verify live OCI permissions, API behavior, or that vendor software sources are selected in your tenancy.

## Multi-OS Example

`envs/dev/main.tf` instantiates the module twice:

| Module | Suffix | OS Family | IAM | Notifications | Schedule |
| --- | --- | --- | --- | --- | --- |
| `osmh_ol8` | `-OL8` | `ORACLE_LINUX_8` | Controlled by `enable_iam` | Enabled | Weekly, Monday |
| `osmh_ol9` | `-OL9` | `ORACLE_LINUX_9` | Disabled (shared from OL8) | Disabled (no ONS topic linked) | Weekly, Wednesday |

You can add more module instances with different suffixes and OS families.

## CI/CD

The workflow in `.github/workflows/terraform.yml` contains three jobs:

- **`checks`** — always runs without OCI credentials. Checks `terraform fmt`, validates and tests `blueprint/` with mocks, and validates `envs/dev/`.
- **`plan`** — runs when repository variables `OCI_STATE_BUCKET` and `OCI_STATE_NAMESPACE` are configured (and skips fork PRs). Initializes the OCI native backend, plans, uploads the saved plan artifact for 5 days, and posts a short success/failure comment on internal pull requests.
- **`apply`** — runs on `main` pushes or manual dispatch after `checks` and `plan`. Gated by the GitHub `production` environment; downloads and applies the exact saved plan (`terraform apply tfplan`).

### Repository variables

| Variable | Required | Description |
| --- | --- | --- |
| `OCI_STATE_BUCKET` | Yes for plan/apply | Object Storage bucket for Terraform state. |
| `OCI_STATE_NAMESPACE` | Yes for plan/apply | Object Storage namespace for the state bucket. |
| `OCI_INSTANCE_COMPARTMENT_ID` | No | Instance compartment if different from `compartment_id`. |
| `OCI_ENABLE_AUTO_REGISTRATION` | No | Set to `true` to enable auto-registration in CI (installs OCI CLI and jq). Defaults to `false`. |

### Repository secrets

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

Configure the `production` GitHub environment with required reviewers before enabling apply. The state bucket must have versioning enabled and permissions limited to the Terraform identity. For stronger security, evaluate OCI workload identity federation instead of long-lived API keys.

## Security & Repository Hygiene

- **No secrets in Git.** `.gitignore` excludes `*.tfvars`, `*.tfvars.json`, `*.tfstate*`, `*.tfplan`, `backend.hcl`, `.terraform/`, `.oci/`, `*.pem`, `*.key`, and `.env*`. Only example files are committed.
- **Placeholder values only.** The repository uses example OCIDs and `example.com` emails; replace them in your local `terraform.tfvars`.
- **Remote state.** The example environment uses the OCI native backend. Protect state with bucket versioning, encryption, and least-privilege access.
- **Least privilege.** Use dedicated OCI credentials for Terraform/CI with only the permissions needed for Compute, IAM, ONS, Object Storage state, and OS Management Hub.
- **Identity domains.** Set `identity_domain_name` when using a secondary identity domain so policy subjects resolve correctly.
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
| `No active SELECTED Oracle vendor software sources` | Vendor sources are not enabled in the tenancy. | Enable them in OCI Software Sources or provide `software_source_ids`. |
| Instance stuck pending registration | Missing IAM policy statements or no network path to OCI services. | Verify the policy uses `{OSMH_MANAGED_INSTANCE_ACCESS}` and grants `manage osmh-family` to the administrator group; add a Service Gateway or NAT Gateway. |
| Scheduled job rejected | `time_next_execution` is in the past or not RFC 3339. | Set a future timestamp such as `2030-01-01T02:00:00Z`. |
| Monthly schedule runs on wrong days | `schedule_day` is for weekly jobs. | Set `frequency = "MONTHLY"` and `schedule_month_day`. |
| Windows `local-exec` failure | Wrong `is_windows_runner` value. | Set `true` on Windows, `false` on Linux/macOS. |
| Bash registration fails on `jq` | `jq` is not installed. | Install `jq` or use manual setup. |
| CI plan/apply skipped | State backend variables are not configured. | Configure `OCI_STATE_BUCKET` and `OCI_STATE_NAMESPACE` plus the required secrets. |
| CI plan/apply fails | Repository secrets missing/invalid or state backend inaccessible. | Verify credentials, bucket permissions, and that the bucket is in the configured region. |

## Manual Console Setup

Prefer a click-through walkthrough or need to enable vendor software sources manually? Follow [CONSOLE_SETUP.md](CONSOLE_SETUP.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). In short:

1. Fork the repository and create a feature branch.
2. Run `terraform fmt -recursive`, `terraform -chdir=blueprint test`, and validation commands above.
3. Keep all credentials, OCIDs, state, and personal emails out of commits.
4. Open a pull request describing the change.

## Security

See [SECURITY.md](SECURITY.md) for responsible disclosure guidance.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
