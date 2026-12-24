# Terraform OCI OS Management Hub

Terraform automation for Oracle Linux patching with [OCI OS Management Hub (OSMH)](https://docs.oracle.com/en-us/iaas/osmh/doc/index.htm).

The project creates and wires the OCI resources needed to register Oracle Linux 8 and Oracle Linux 9 instances, group them, and run recurring patch jobs with optional email notifications.

## What This Project Creates

| Component | Purpose |
| --- | --- |
| IAM dynamic group and policy | Allows OSMH agents to self-register and lets administrators manage OSMH resources. |
| Vendor software source discovery | Finds selected, active Oracle Linux vendor sources in the tenancy. |
| Registration profile | `SOFTWARESOURCE` profile for OL8 and OL9 instances. |
| Instance discovery | Finds `RUNNING` compute instances in the target compartment. |
| Registration script | Enables the Oracle Cloud Agent `OS Management Hub Agent` plugin and attaches the registration profile. |
| Managed instance group | Groups registered OSMH managed instances for the OS family. |
| Scheduled job | Runs weekly or monthly `UPDATE_ALL` / `UPDATE_SECURITY` patching. |
| ONS topic and subscription | Optional email notifications for OSMH events. |

## Repository Structure

```text
.
├── blueprint/                  # Reusable Terraform module for OSMH
│   ├── main.tf
│   ├── outputs.tf
│   └── variables.tf
├── envs/dev/                   # Example development environment
│   ├── main.tf
│   ├── variables.tf
│   └── terraform.tfvars.example
├── scripts/
│   ├── register_instances.ps1  # Windows/PowerShell registration script
│   └── register_instances.sh   # Linux/macOS registration script
├── CONSOLE_SETUP.md            # Manual OCI Console setup guide
├── LICENSE
└── README.md
```

## Prerequisites

- Terraform `>= 1.5.0` (the CI workflow uses `1.7.0`).
- OCI CLI installed and authenticated (`oci setup config`) if auto-registration is enabled.
- `jq` installed when using the Bash registration script.
- OCI credentials with permissions to manage Compute instances, IAM, ONS, and OS Management Hub.
- Vendor software sources must be **Selected** and **Active** in the tenancy. See [CONSOLE_SETUP.md](CONSOLE_SETUP.md) if you need to enable them manually.
- Private instances need a route to OCI services (for example, a Service Gateway or NAT Gateway) so the agent can download its plugin manifest.

## Quick Start

1. Configure OCI credentials:

   ```bash
   oci setup config
   ```

2. Create your environment configuration from the example:

   ```bash
   cd envs/dev
   cp terraform.tfvars.example terraform.tfvars
   ```

3. Edit `envs/dev/terraform.tfvars` and set at least:

   - `tenancy_ocid`
   - `compartment_id`
   - `time_next_execution` — a future RFC 3339 timestamp
   - `notification_email`
   - `is_windows_runner` — `false` on Linux/macOS, `true` on Windows

4. Initialize and apply:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

## Configuration

Key inputs in `blueprint/variables.tf`:

| Variable | Description | Default |
| --- | --- | --- |
| `region` | OCI region | `us-ashburn-1` |
| `compartment_id` | Compartment for OSMH resources | required |
| `tenancy_ocid` | Tenancy OCID, used for IAM and vendor source discovery | `""` |
| `environment` | Environment prefix such as `dev`, `stg`, `prd` | `dev` |
| `enable_iam` | Create dynamic group and policy | `true` |
| `existing_dynamic_group_name` | Existing dynamic group name to use instead of creating one | `""` |
| `osmh_admin_group_name` | IAM group that administers OSMH | `Administrators` |
| `instance_ids` | Explicit compute instance OCIDs to target | `[]` |
| `instance_compartment_id` | Compartment where instances live | `compartment_id` |
| `os_family` | `ORACLE_LINUX_8` or `ORACLE_LINUX_9` | `ORACLE_LINUX_9` |
| `arch_type` | `X86_64` or `AARCH64` | `X86_64` |
| `software_source_ids` | Explicit software source OCIDs; empty means auto-discover | `[]` |
| `os_version_filter` | Optional display-name filter for source discovery | `""` |
| `enable_auto_registration` | Run the registration script with `local-exec` | `false` |
| `is_windows_runner` | Use PowerShell instead of Bash | `true` |
| `enable_scheduled_job` | Create the recurring patch job | `true` |
| `update_type` | `ALL` or `SECURITY` | `ALL` |
| `frequency` | `WEEKLY` or `MONTHLY` | `WEEKLY` |
| `schedule_day` | `MO`, `TU`, `WE`, `TH`, `FR`, `SA`, `SU` | `SU` |
| `time_next_execution` | RFC 3339 timestamp for the next job run | required |
| `enable_notifications` | Create an ONS topic and email subscription | `true` |
| `notification_email` | Subscription email address | `""` |
| `resource_suffix` | Suffix used to avoid resource name collisions | `""` |

## How Registration Works

When `enable_auto_registration = true`, Terraform runs the registration script during apply:

1. Discover `RUNNING` compute instances in `instance_compartment_id` (or use `instance_ids`).
2. Enable the Oracle Cloud Agent `OS Management Hub Agent` plugin if it is not already enabled.
3. Wait for instances to appear as OSMH managed instances.
4. Attach the registration profile matching the module's OS family.

The module's managed instance group is refreshed from registered managed instances matching its OS family. New instances that finish registration should be picked up on the next apply.

If you prefer a manual workflow, set `enable_auto_registration = false` and follow [CONSOLE_SETUP.md](CONSOLE_SETUP.md).

## Multi-OS Example

`envs/dev/main.tf` instantiates the module twice:

- `osmh_ol8` with suffix `-OL8`, `ORACLE_LINUX_8`, Monday schedule, and notifications enabled.
- `osmh_ol9` with suffix `-OL9`, `ORACLE_LINUX_9`, Wednesday schedule, and IAM/notifications disabled because they are shared with the OL8 module.

You can extend the pattern with additional suffixes and OS families.

## Verification

```bash
# List managed instances in your compartment
oci os-management-hub managed-instance list --compartment-id <compartment-ocid>

# List managed instance groups
oci os-management-hub managed-instance-group list --compartment-id <compartment-ocid>

# List scheduled jobs
oci os-management-hub scheduled-job list --compartment-id <compartment-ocid>
```

In the OCI Console, check:

**Observability & Management > OS Management Hub > Instances**

## CI/CD

The GitHub Actions workflow in `.github/workflows/terraform.yml` runs:

- `terraform init`, `validate`, and `plan` on pull requests and pushes.
- `terraform apply` on pushes to `main` (subject to the `production` environment).

Configure these repository secrets:

| Secret | Description |
| --- | --- |
| `OCI_PRIVATE_KEY` | OCI API signing private key |
| `OCI_USER_OCID` | OCI user OCID |
| `OCI_FINGERPRINT` | API key fingerprint |
| `OCI_TENANCY_OCID` | Tenancy OCID |
| `OCI_REGION` | OCI region |
| `OCI_COMPARTMENT_ID` | Target compartment OCID |
| `OCI_NOTIFICATION_EMAIL` | Notification email address |
| `OCI_TIME_NEXT_EXECUTION` | Future RFC 3339 timestamp |

For team or production use, configure a remote Terraform backend (for example, OCI Object Storage) so CI runs share state. Do not commit `.tfstate`, `.tfplan`, or `.tfvars` files.

## Security Notes

- Never commit `terraform.tfvars`, state files, or OCI private keys. They are excluded by `.gitignore`.
- Use least-privilege OCI IAM credentials for automation.
- Email subscriptions require confirmation in OCI before notifications are delivered.
- Review `terraform plan` output before applying, especially changes to IAM or instance registration.

## Troubleshooting

- **`No RUNNING instances found`**: confirm `instance_compartment_id` and that instances are running.
- **`OSMH plugin not found`**: update Oracle Cloud Agent to version 1.40 or newer on the instance.
- **Instance stuck pending registration**: verify the dynamic group policy includes `use osms-managed-instances` and `use osmh-family`, and that the subnet can reach OCI services.
- **Scheduled job rejected**: make sure `time_next_execution` is in the future and uses RFC 3339 format.
- **Windows local-exec failure**: set `is_windows_runner = true` on Windows or `false` on Linux/macOS.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
