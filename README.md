# LinOSManagement - OCI OS Management Hub Automation

Production-ready Terraform automation for Oracle Linux patching using OCI OS Management Hub (OSMH). This project supports concurrent management of Oracle Linux 8 and 9 instances with automated registration and scheduled patching.

---

## 🚀 Project History & Lessons Learned

During this project, we encountered and solved several real-world OCI automation hurdles. Below is a log of the issues and their verified solutions.

### 1. Software Source "Not Selected" Error
*   **Issue**: Registration profile creation failed because the auto-discovery found "UNSELECTED" vendor sources in the tenancy.
*   **Solution**: Updated the `oci_os_management_hub_software_sources` data source to strictly filter for `availability = ["SELECTED"]` and `state = ["ACTIVE"]`.

### 2. Multi-OS Naming Collisions
*   **Issue**: Managing OL8 and OL9 simultaneously caused resource naming conflicts (e.g., two Groups with the same name).
*   **Solution**: Refactored the `blueprint` module to be "suffix-aware." Added a `resource_suffix` variable and updated the environment to use two independent module calls (`osmh_ol8` and `osmh_ol9`).

### 3. Private Instance Isolation (The "Plugin Not Present" Error)
*   **Issue**: Test instances created without public IPs were failing registration. The OCI CLI returned "Plugin not present" because the agent on the VM couldn't reach OCI services to download its plugin manifest.
*   **Solution**: Confirmed the implementation of a **Service Gateway** and a **Route Table** for the private subnet. This provided a secure path to OCI Services, allowing the agent to check in successfully.

### 4. IAM Policy "Impossible Equality" Bug
*   **Issue**: Instances were enabled but not "detected" as managed instances. We found a bug in the policy where it tried to match an Instance OCID with a Managed Instance OCID (`request.principal.id = target.managed-instance.id`).
*   **Solution**: Updated the policy to a broader `Allow dynamic-group ... to {OSMH_MANAGED_INSTANCE_ACCESS}` statement to permit the initial self-registration.

---

## 🛠️ How to Use This Repo

### 1. Prerequisites
*   **OCI CLI** installed and configured (`oci setup config`).
*   **Terraform** installed (v1.5+ recommended).
*   **Subnet with Egress**: Private instances MUST have a Service Gateway or NAT Gateway in their route table.

### 2. Quick Start
1.  Clone the repository.
2.  Navigate to `envs/dev/`.
3.  Configure your `terraform.tfvars` with your Compartment and Tenancy OCIDs.
4.  Run the deployment:
    ```bash
    terraform init
    terraform apply -auto-approve
    ```

### 3. Adding New Instances
Simply create an Oracle Linux instance in the target compartment. On the next `terraform apply`, the automation will:
1.  Discover the instance.
2.  Enable the OSMH Agent plugin.
3.  Attach the correct Registration Profile (OL8 or OL9).
4.  Add it to the Managed Instance Group for automated patching.

---

## 🧪 Testing & Verification Guide

### 1. Creating a Test Instance (UI Steps)
Follow these steps to create an instance that is "blindly" compatible with this system:
1.  **Image**: Oracle Linux 8 or 9 (Standard OCI Image).
2.  **Networking**:
    *   Select your VCN and a **Public Subnet** (even if you don't assign a Public IP).
    *   **Public IP**: Select "No Public IP" (to test private management).
3.  **Oracle Cloud Agent**: Ensure "Oracle Cloud Agent" is enabled (default is enabled).
4.  **Wait**: Give the instance ~5 minutes to finish its first boot before running the registration automation.

### 2. Verifying Deployment
*   **CLI Check**:
    ```bash
    oci os-management-hub managed-instance list --compartment-id <your-cid>
    ```
*   **Console Check**:
    Go to **Observability & Management > OS Management Hub > Instances**. You should see your instance listed as "Active."

---

## 📖 Related Guides
*   [Manual GUI Setup Guide](CONSOLE_SETUP.md): How to set up everything manually in the OCI Console.
