# LinOSManagement - OCI OS Management Hub

Production-ready Terraform module for automated Oracle Linux patching using OCI OS Management Hub.

## Architecture

```
LinOSManagement/
├── blueprint/                 # Reusable Terraform module
│   ├── main.tf               # IAM, Profile, MIG, Job, ONS
│   ├── variables.tf          # Input variables
│   └── outputs.tf            # Output values
├── envs/
│   └── dev/                  # Dev environment
│       ├── main.tf           # Module instantiation
│       └── terraform.tfvars  # Local credentials (NOT committed)
├── .github/
│   └── workflows/
│       └── terraform.yml     # CI/CD pipeline
└── .gitignore                # Excludes sensitive files
```

## Resources Created

| Resource                  | Description                                    |
| ------------------------- | ---------------------------------------------- |
| IAM Dynamic Group         | Compartment-based group for OSMH agent access          |
| IAM Policy                | Grants OSMH service permissions                |
| Software Source (data)    | Auto-discovers Oracle Linux vendor sources     |
| Registration Profile      | SOFTWARESOURCE profile for instance registration |
| Instance Discovery (data) | Compartment-based blanket discovery of RUNNING instances       |
| Managed Instance Group    | Groups registered OSMH instances               |
| Scheduled Job             | Automated patching (WEEKLY/MONTHLY)            |
| Notification Topic        | ONS topic for alerts                           |
| Email Subscription        | Email notifications                            |

## Provider Requirements

| Provider     | Source         | Version       |
| ------------ | -------------- | ------------- |
| OCI (module) | `oracle/oci`   | `>= 5.0.0`    |
| OCI (env)    | `oracle/oci`   | `~> 8.0`      |

OCI authentication is configured via `~/.oci/config` or environment variables. See [OCI CLI Configuration](https://docs.oracle.com/en-us/iaas/Content/API/Concepts/cliconcepts.htm).

## Execution Flow

```
1. IAM (Dynamic Group + Policy)
2. Software Sources (auto-discovered) + Registration Profile
3. Instance Discovery (Compartment-based)
4. Instance Registration (Auto-executed via script if enable_auto_registration=true)
5. Managed Instance Group (with OSMH instance OCIDs)
6. Scheduled Jobs + Notifications
```

## Naming Convention

Resources are named using the pattern `{ENVIRONMENT}-{type}`:

| Resource              | Example Name          |
| --------------------- | --------------------- |
| Dynamic Group         | `DEV-OSMH-Instances`  |
| IAM Policy            | `DEV-OSMH-Policy`     |
| Registration Profile  | `DEV-OSMH-Profile`    |
| Managed Instance Group| `DEV-Linux-Group`     |
| Scheduled Job         | `DEV-All-Updates`     |
| Notification Topic    | `DEV-OSMH-Notifications` |

The prefix is derived from `upper(var.environment)`.

## IAM Policy Statements

The IAM policy grants the following permissions:

| Statement | Description |
| --------- | ----------- |
| `Allow dynamic-group {name} to {OSMH_MANAGED_INSTANCE_ACCESS} in compartment id {cid}` | Lets OSMH agent on target compartment instances communicate with the service |
| `Allow group {admin} to manage osmh-family in compartment id {cid}` | Full OSMH management for admin group |
| `Allow group {admin} to manage instance-family in compartment id {cid}` | Instance lifecycle management |
| `Allow group {admin} to read osmh-profiles in tenancy` | Read registration profiles across tenancy |
| `Allow group {admin} to read osmh-software-sources in tenancy` | Read software sources across tenancy |

## Instance Preparation (Prerequisite)

OCI instances use **Oracle Cloud Agent (OCA)** — NOT osmh-agent. Registration is done
by enabling the OCA "OS Management Hub Agent" plugin.

### Requirements

1. Oracle Cloud Agent (OCA) version 1.40+ installed on instances
2. Instances must be RUNNING
3. Instances must reside in the target compartment
4. Network access to OSMH endpoints
5. OCI CLI installed on your machine

### Register Existing Instances

> **Note:** Auto-registration during `terraform apply` is supported using `enable_auto_registration = true`. The script natively detects if it's running via Windows (`powershell.exe`) or Linux (`bash`) using `is_windows_runner`. If you prefer to register manually, leave `enable_auto_registration = false` (default) and follow the steps below.

After `terraform apply` creates the IAM and Profile, register instances with OCI CLI manually:

```bash
# Set environment variables
export COMPARTMENT_ID="<your-compartment-ocid>"
export PROFILE_ID="<terraform output: profile_id>"
export REGION="<your-region>"

# Step 1: Discover ALL RUNNING instances
INSTANCES=$(oci compute instance list \
  --compartment-id "$COMPARTMENT_ID" \
  --lifecycle-state RUNNING \
  --region "$REGION" \
  --all \
  --query "data[*].id" \
  --output json)

echo "Found $(echo $INSTANCES | jq length) instance(s)"

# Step 2: Enable the OSMH Agent plugin on each instance
for INSTANCE_ID in $(echo $INSTANCES | jq -r ".[]"); do
  echo "Enabling plugin on $INSTANCE_ID"
  oci compute instance update-plugin \
    --instance-id "$INSTANCE_ID" \
    --plugin-name "OS Management Hub Agent" \
    --desired-state RUNNING \
    --region "$REGION" \
    --force
done

# Step 3: Wait for plugins to activate (60 seconds)
echo "Waiting 60 seconds for plugins to activate..."
sleep 60

# Step 4: List OSMH managed instances
MANAGED=$(oci os-management-hub managed-instance list \
  --compartment-id "$COMPARTMENT_ID" \
  --os-family ORACLE_LINUX \
  --region "$REGION" \
  --all \
  --query "data.items[?status == 'ACTIVE'].id" \
  --output json)

echo "Found $(echo $MANAGED | jq length) ACTIVE managed instance(s)"

# Step 5: Attach registration profile to each managed instance
for MANAGED_ID in $(echo $MANAGED | jq -r ".[]"); do
  echo "Attaching profile to $MANAGED_ID"
  oci os-management-hub managed-instance attach-profile \
    --managed-instance-id "$MANAGED_ID" \
    --profile-id "$PROFILE_ID" \
    --region "$REGION"
done
```

> **Note:** `jq` is required for JSON parsing. Install with `sudo dnf install -y jq` or `brew install jq`.

### For New Instances (Cloud-Init)

When creating new instances, enable the OSMH plugin:

```bash
oci compute-instance-agent plugin enable \
  --instance-id <instance-ocid> \
  --plugin-name "OS Management Hub Agent"
```

Or via cloud-init user data:
```yaml
runcmd:
  - oci compute-instance-agent plugin enable --plugin-name "OS Management Hub Agent" || true
```

### Verify Registration

After running the registration commands:
1. Wait 5-10 minutes
2. Check OCI Console: **Observability & Management > OS Management Hub > Instances**
3. Status should show "Active"
4. Run `terraform apply` again to update the Managed Instance Group

## Usage

### Module Invocation

```hcl
module "osmh" {
  source = "../../blueprint"  # or git URL for remote usage

  # Required
  compartment_id      = var.compartment_id
  time_next_execution = "2026-04-01T02:00:00Z"

  # Environment
  environment    = "dev"
  tenancy_ocid   = var.tenancy_ocid

  # Instance Targeting
  instance_compartment_id = ""  # Leaves empty to use main compartment_id
  # instance_ids     = ["ocid1.instance.oc1..xxx"]  # Optional: hardcoded OCIDs

  # IAM
  enable_iam            = true
  osmh_admin_group_name = "Administrators"

  # Scheduled Job
  enable_scheduled_job   = true
  update_type            = "ALL"
  frequency              = "WEEKLY"
  schedule_day           = "SU"
  reboot_timeout_in_mins = 30
  retry_intervals        = [5, 10, 15]

  # Notifications
  enable_notifications = true
  notification_email   = "ops-team@example.com"

  # Tags
  freeform_tags = {
    project = "os-management-hub"
  }
}
```

### GitHub CI/CD (Recommended)

The pipeline uses **GitHub Secrets** for authentication (no local file needed).

#### Required GitHub Secrets

| Secret Name        | Description                    |
| ------------------ | ------------------------------ |
| OCI_TENANCY_OCID   | Your OCI Tenancy OCID          |
| OCI_USER_OCID      | Your OCI User OCID             |
| OCI_FINGERPRINT    | API Key Fingerprint            |
| OCI_PRIVATE_KEY    | Full PEM file content          |
| OCI_REGION         | OCI Region (e.g. us-ashburn-1) |

#### How to Add Secrets

1. Go to **Settings** → **Secrets and variables** → **Actions**
2. Click **New repository secret**
3. Add each secret listed above

#### Pipeline Behavior

| Trigger        | Action                                   |
| -------------- | ---------------------------------------- |
| Pull Request   | Runs `terraform plan` and comments on PR |
| Push to `main` | Runs `terraform apply` automatically     |

## Instance Discovery

### Compartment Blanket (Default)

The module will automatically discover and register *all* running instances located inside your target compartment. If you don't supply `instance_compartment_id`, it looks inside the main `compartment_id`.

### Hardcoded OCIDs (Optional)

```hcl
instance_ids = ["ocid1.instance.oc1..xxx", "ocid1.instance.oc1..yyy"]
```

## Variables

| Variable                | Description                                    | Type          | Default                          |
| ----------------------- | ---------------------------------------------- | ------------- | -------------------------------- |
| `region`                | OCI Region                                     | `string`      | `us-ashburn-1`                   |
| `compartment_id`        | OCI Compartment OCID                           | `string`      | Required                         |
| `tenancy_ocid`          | OCI Tenancy OCID (for IAM resources)           | `string`      | `""`                             |
| `environment`           | Environment name (dev/stg/prd)                 | `string`      | `dev`                            |
| `instance_compartment_id`| Target compartment for instances (empty=default)| `string`      | `""`                             |
| `instance_ids`          | List of instance OCIDs (empty = compartment default)| `list(string)`| `[]`                             |
| `enable_auto_registration`| Enable automatic OSMH plugin enablement        | `bool`        | `false`                          |
| `is_windows_runner`     | Set true if running Terraform on Windows OS    | `bool`        | `true`                           |
| `arch_type`             | X86_64 or AARCH64                              | `string`      | `X86_64`                         |
| `software_source_ids`   | Software source OCIDs (empty = auto-discover)  | `list(string)`| `[]`                             |
| `os_version_filter`     | Filter by Oracle Linux version (e.g., "8")     | `string`      | `""`                             |
| `os_family_versions`    | Oracle Linux versions to target                | `list(string)`| `["ORACLE_LINUX_8", "ORACLE_LINUX_9"]` |
| `enable_iam`            | Create IAM resources (DGP, Policy, Profile)    | `bool`        | `true`                           |
| `osmh_admin_group_name` | User group name for OSMH admins                | `string`      | `Administrators`                 |
| `is_default_profile`    | Set profile as default for registration        | `bool`        | `false`                          |
| `update_type`           | ALL or SECURITY                                | `string`      | `ALL`                            |
| `frequency`             | WEEKLY or MONTHLY                              | `string`      | `WEEKLY`                         |
| `schedule_day`          | Day of week (MO-SU)                            | `string`      | `SU`                             |
| `time_next_execution`   | RFC 3339 datetime                              | `string`      | Required                         |
| `reboot_timeout_in_mins`| Timeout for reboot operations (mins)           | `number`      | `30`                             |
| `enable_scheduled_job`  | Enable/disable job                             | `bool`        | `true`                           |
| `enable_notifications`  | Enable/disable ONS                             | `bool`        | `true`                           |
| `notification_email`    | Alert email address                            | `string`      | `""`                             |
| `retry_intervals`       | Retry intervals (mins)                         | `list(number)`| `[5, 10, 15]`                    |
| `freeform_tags`         | Freeform tags for resources                    | `map(string)` | `{}`                             |

## Outputs

| Output                          | Description                             |
| ------------------------------- | --------------------------------------- |
| `dynamic_group_id`              | IAM Dynamic Group OCID                  |
| `dynamic_group_name`            | IAM Dynamic Group name                  |
| `policy_id`                     | IAM Policy OCID                         |
| `policy_name`                   | IAM Policy name                         |
| `profile_id`                    | Registration Profile OCID               |
| `profile_name`                  | Registration Profile name               |
| `effective_software_source_ids` | Software source OCIDs in use            |
| `auto_discovered_source_ids`    | Auto-discovered vendor source OCIDs     |
| `auto_discovered_source_count`  | Number of auto-discovered sources       |
| `discovered_instance_ids`       | Discovered compute instance OCIDs       |
| `instance_ids`                  | Compute instance OCIDs used             |
| `registered_osmh_instance_ids`  | Registered OSMH managed instance OCIDs  |
| `registered_osmh_instance_count`| Number of registered OSMH instances     |
| `group_id`                      | Managed Instance Group OCID             |
| `group_name`                    | Group display name                      |
| `job_id`                        | Scheduled Job OCID                      |
| `job_name`                      | Scheduled Job display name              |
| `notification_topic_id`         | ONS Topic OCID                          |
| `notification_topic_name`       | ONS Topic name                          |
| `email_subscription_id`         | Email subscription OCID                 |
