# Manual GUI Setup Guide - OCI OS Management Hub

> For an automated Terraform setup, see [README.md](README.md). Use this guide if you prefer to create the OCI resources manually through the Console.

This guide provides step-by-step instructions to set up the **OS Management Hub (OSMH)** manually via the OCI Console (GUI). Follow these steps in order to create a working patching environment.

---

## Part 1: IAM Setup (The Foundation)

Before you touch the OS Management Hub, you must grant permissions for your instances to talk to the service.

### 1. Create a Dynamic Group
1.  Go to **Identity & Security > Dynamic Groups**.
2.  Click **Create Dynamic Group**.
3.  **Name**: `OSMH-Instances-Group`
4.  **Matching Rules**:
    `ALL {instance.compartment.id = 'ocid1.compartment.oc1..your-compartment-id'}`
5.  Click **Create**.

> Dynamic group matching does not inherit child compartments. If instances live in child compartments, add a rule for each compartment or use one `ANY {...}` rule.

### 2. Create an IAM Policy
1.  Go to **Identity & Security > Policies**.
2.  Click **Create Policy**.
3.  **Name**: `OSMH-Management-Policy`
4.  **Policy Builder (Manual)**: Add the following statements:

    ```text
    Allow dynamic-group Default/OSMH-Instances-Group to {OSMH_MANAGED_INSTANCE_ACCESS} in tenancy where request.principal.id = target.managed-instance.id
    Allow group Default/Administrators to manage osmh-family in tenancy
    ```

    Replace `Default` with your identity domain name when using a secondary identity domain. Adjust the administrator group and compartment scope to match your tenancy policy requirements.
5.  Click **Create**.

---

## Part 2: Enabling Software Sources

OCI prevents adding software sources to profiles unless they are "Selected" in your tenancy.

1.  Go to **Observability & Management > OS Management Hub > Software Sources**.
2.  Click **Add Vendor Software Sources**.
3.  Filter by **OS Family** (Oracle Linux 8 or 9) and **Architecture** (X86_64).
4.  Select the base OS sources (e.g., `Oracle Linux 8 BaseOS Latest`).
5.  Click **Add**. 
6.  **Wait**: Ensure the status changes to **Active** before proceeding.

---

## Part 3: Creating a Registration Profile

A profile tells an instance which software sources and groups to join when it registers.

1.  Go to **Observability & Management > OS Management Hub > Profiles**.
2.  Click **Create Profile**.
3.  **Basic Info**:
    *   **Name**: `OL8-Registration-Profile`
    *   **Profile Type**: `Software source`
    *   **OS Family**: `Oracle Linux 8` and **Architecture**: `X86_64`
    *   **Registration Type**: `Oracle Linux` (`OCI_LINUX`)
4.  **Software Sources**: Select the vendor sources you enabled in Part 2.
5.  **Finish**: Click **Create**.

---

## Part 4: Managing Instances

Now you must "onboard" your actual VM instances.

### 1. Enable the Agent Plugin on the VM
1.  Go to **Compute > Instances > [Your Instance]**.
2.  Click the **Oracle Cloud Agent** tab.
3.  Find **OS Management Hub Agent** in the list.
4.  Toggle the switch to **Enabled**.
5.  **Wait 5-10 minutes** for the agent to install and check in.

### 2. Register the Instance
1.  Go to **Observability & Management > OS Management Hub > Instances**.
  2.  Your instance should eventually appear in the Instances list with status "Registration In Progress" or similar.
3.  Click on the instance name.
4.  Click **Register Managed Instance**.
5.  Select the **Registration Profile** you created in Part 3.
6.  Click **Register**.

---

## Part 5: Automation (Groups & Jobs)

### 1. Create a Managed Instance Group
1.  Go to **Observability & Management > OS Management Hub > Managed Instance Groups**.
2.  Click **Create Managed Instance Group**.
3.  **Name**: `Production-OL8-Group`.
4.  **Software Sources**: Select the same sources used in the profile.
5.  Add your registered instance to this group.

### 2. Create a Scheduled Job
1.  Click into your new **Managed Instance Group**.
2.  Go to **Scheduled Jobs** on the left sidebar.
3.  Click **Create Scheduled Job**.
4.  **Operation Type**: `Update All` (or `Install Security Updates`).
5.  **Schedule**: Set to `Recurring` and pick a time (e.g., Sunday at 2 AM).
6.  Click **Create**.

---

**Success!** Your Oracle Linux instances are now being patched automatically every week.
