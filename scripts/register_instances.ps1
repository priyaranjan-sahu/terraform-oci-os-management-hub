# =============================================================================
# OCI OS Management Hub - Instance Registration Script (PowerShell)
# =============================================================================
# Enables the Oracle Cloud Agent (OCA) "OS Management Hub Agent" plugin
# on all Oracle Linux instances in a compartment.
#
# Prerequisites:
#   - OCI CLI installed and configured
#   - Terraform has been applied (profile and IAM created)
#
# Usage:
#   $env:COMPARTMENT_ID = "ocid1.compartment.oc1..xxxxx"
#   $env:PROFILE_ID = "<terraform output: profile_id>"
#   $env:REGION = "us-ashburn-1"
#   .\scripts\register_instances.ps1
# =============================================================================

param(
    [string]$CompartmentId = $env:COMPARTMENT_ID,
    [string]$ProfileId = $env:PROFILE_ID,
    [string]$Region = $env:REGION,
    [string]$InstanceCompartmentId = $env:INSTANCE_COMPARTMENT_ID,
    [string]$InstanceIds = $env:INSTANCE_IDS,
    [string]$OsFamily = $env:OS_FAMILY
)

if ([string]::IsNullOrEmpty($Region)) { $Region = "us-ashburn-1" }
if ($InstanceCompartmentId -match '^"(.*)"$') { $InstanceCompartmentId = $Matches[1] }
if ([string]::IsNullOrEmpty($InstanceCompartmentId)) { $InstanceCompartmentId = $CompartmentId }
if ($InstanceIds -eq '""') { $InstanceIds = "" }

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrEmpty($CompartmentId)) {
    Write-Error "ERROR: Set COMPARTMENT_ID environment variable or pass -CompartmentId parameter"
    exit 1
}

if ([string]::IsNullOrEmpty($ProfileId)) {
    Write-Error "ERROR: Set PROFILE_ID environment variable or pass -ProfileId parameter"
    exit 1
}

Write-Host "=========================================="
Write-Host "OS Management Hub - Instance Registration"
Write-Host "=========================================="
Write-Host "Compartment: $CompartmentId"
Write-Host "Profile:     $ProfileId"
Write-Host "Region:      $Region"
Write-Host "Instance Compartment: $InstanceCompartmentId"
if (-Not [string]::IsNullOrEmpty($InstanceIds)) {
    Write-Host "Specific IDs: Provided"
}
else {
    Write-Host "Specific IDs: None (Targeting all instances in compartment)"
}
Write-Host ""

# Check OCI CLI
try {
    $null = Get-Command oci -ErrorAction Stop
}
catch {
    Write-Error "ERROR: OCI CLI is not installed or not in PATH."
    exit 1
}

# Step 1: Discover instances
Write-Host "[1/5] Discovering RUNNING instances..."

$instances = @()

if (-Not [string]::IsNullOrEmpty($InstanceIds)) {
    $idArray = $InstanceIds.Split(',')
    foreach ($id in $idArray) {
        $instances += [PSCustomObject]@{ id = $id.Trim(); name = $id.Trim() }
    }
}
else {
    $instancesJson = oci compute instance list `
        --compartment-id $InstanceCompartmentId `
        --lifecycle-state RUNNING `
        --region $Region `
        --all `
        --output json 2>$null

    if (-Not [string]::IsNullOrEmpty($instancesJson)) {
        $parsed = $instancesJson | ConvertFrom-Json
        if ($parsed -and $parsed.data) {
            foreach ($item in $parsed.data) {
                $instances += [PSCustomObject]@{
                    id   = $item.id
                    name = $item.'display-name'
                }
            }
        }
    }
}

$instanceCount = $instances.Count

if ($instanceCount -eq 0) {
    Write-Host "WARNING: No RUNNING instances found."
    exit 0
}

Write-Host "Found $instanceCount instance(s) to process."
Write-Host ""

# Step 2: Enable OSMH plugin
Write-Host "[2/5] Enabling OS Management Hub Agent plugin..."

$success = 0
$failed = 0
$skipped = 0

foreach ($instance in $instances) {
    Write-Host "  Processing: $($instance.name) ($($instance.id))"

    # Get agent plugin list
    $pluginsJson = oci instance-agent plugin list --instanceagent-id "$($instance.id)" --compartment-id "$InstanceCompartmentId" --region "$Region" --output json 2>$null

    $pluginFound = $false
    $pluginStatus = "UNKNOWN"

    if (-Not [string]::IsNullOrEmpty($pluginsJson)) {
        $pluginsParsed = $pluginsJson | ConvertFrom-Json
        if ($pluginsParsed -and $pluginsParsed.data) {
            foreach ($p in $pluginsParsed.data) {
                if ($p.name -eq "OS Management Hub Agent") {
                    $pluginFound = $true
                    $pluginStatus = $p.status
                    break
                }
            }
        }
    }

    if (-Not $pluginFound) {
        Write-Host "    WARNING: OSMH plugin not found (OCA version may be < 1.40)"
        $failed++
        continue
    }

    Write-Host "    Current plugin status: $pluginStatus"

    if ($pluginStatus -eq "RUNNING" -or $pluginStatus -eq "ENABLED") {
        Write-Host "    Plugin already enabled. Skipping."
        $skipped++
        continue
    }

    $agentConfigJson = '{"pluginsConfig":[{"name":"OS Management Hub Agent","desiredState":"ENABLED"}]}'
    $tempFile = [System.IO.Path]::Combine($env:TEMP, "agent_config_$(Get-Random).json")
    Set-Content -Path $tempFile -Value $agentConfigJson -NoNewline

    oci compute instance update --instance-id "$($instance.id)" --agent-config "file://$tempFile" --region "$Region" --force 2>&1 | Out-Null
    $updateExitCode = $LASTEXITCODE

    Remove-Item -Path $tempFile -Force -ErrorAction SilentlyContinue

    if ($updateExitCode -eq 0) {
        Write-Host "    Plugin update request sent successfully."
        $success++
    }
    else {
        Write-Host "    WARNING: Failed to request plugin update. OCI CLI exit code: $updateExitCode"
        $failed++
    }
}

Write-Host ""
Write-Host "Plugin enablement: $success enabled, $skipped already running, $failed failed"
Write-Host ""

# Step 3: Wait for activation
if ($success -gt 0) {
    Write-Host "[3/5] Waiting up to 10 minutes for plugins to activate and instances to register..."
    $maxWaitSeconds = 600  # 10 minutes
    $checkInterval = 30    # Check every 30 seconds
    $elapsed = 0
    while ($elapsed -lt $maxWaitSeconds) {
        Start-Sleep -Seconds $checkInterval
        $elapsed += $checkInterval

        $managedCount = 0
        # Check for managed instances to see if registration is progressing
        $managedJson = oci os-management-hub managed-instance list `
            --compartment-id $CompartmentId `
            --region $Region `
            --all `
            --output json 2>$null

        if ($managedJson) {
            $parsed = $managedJson | ConvertFrom-Json
            $managedCount = 0
            if ($parsed.data.items) {
                $managedCount = $parsed.data.items.Count
            }
            if ($managedCount -ge $success) {  # At least as many as we enabled
                Write-Host "  Detected $managedCount managed instances after $elapsed seconds"
                break
            }
        }
        Write-Host "  Waited $elapsed seconds... ($managedCount managed instances found so far)"
    }
}
else {
    Write-Host "[3/5] No new plugins to activate."
}

# Step 4: Check for registered managed instances
Write-Host "[4/5] Checking for registered OSMH managed instances..."

$managedJson = oci os-management-hub managed-instance list --compartment-id $CompartmentId --os-family $OsFamily --region $Region --all --output json 2>$null

if ($managedJson -match '^\s*\[' -or $managedJson -match '^\s*\{') {
    $managedParsed = $managedJson | ConvertFrom-Json
    if ($managedParsed -and $managedParsed.data -and $managedParsed.data.items) {
        $managedInstances = $managedParsed.data.items
    }
    else {
        $managedInstances = @()
    }
}
else {
    $managedInstances = @()
}
$managedCount = $managedInstances.Count

if ($managedCount -eq 0) {
    Write-Host "WARNING: No OSMH managed instances found yet."
    Write-Host ""
    Write-Host "TROUBLESHOOTING:"
    Write-Host "1. Verify Oracle Cloud Agent version is >= 1.40 on the instances"
    Write-Host "   SSH into instances and run: sudo oracle-cloud-agent --version"
    Write-Host "2. Check OSMH agent plugin status:"
    Write-Host "   sudo oracle-cloud-agent plugin status --name 'OS Management Hub Agent'"
    Write-Host "3. If plugin is missing, update OCA:"
    Write-Host "   sudo dnf update oracle-cloud-agent -y"
    Write-Host "   sudo systemctl restart oracle-cloud-agent"
    Write-Host "4. Verify dynamic group membership in OCI Console"
    Write-Host "5. Wait 10-15 minutes and re-run 'terraform apply'"
}
else {
    $attachSuccess = 0
    $attachSkip = 0

    foreach ($mi in $managedInstances) {
        Write-Host "  $($mi.name): status=$($mi.status)"

        oci os-management-hub managed-instance attach-profile --managed-instance-id "$($mi.id)" --profile-id "$ProfileId" --region "$Region" 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "    Profile attached."
            $attachSuccess++
        }
        else {
            Write-Host "    Profile may already be attached or attachment failed."
            $attachSkip++
        }
    }

    Write-Host ""
    Write-Host "Profile attachment: $attachSuccess attached, $attachSkip skipped"
}

# Step 5: Summary
Write-Host ""
Write-Host "[5/5] Summary:"
Write-Host "  Instances found:         $instanceCount"
Write-Host "  Plugins enabled:         $success"
Write-Host "  Plugins already running: $skipped"
Write-Host "  Plugin failures:         $failed"
Write-Host "  OSMH managed instances:  $managedCount"
Write-Host ""
Write-Host "=========================================="
Write-Host "Registration complete."
Write-Host ""
Write-Host "Next steps:"
Write-Host "1. Wait 5-10 minutes for registration to complete"
Write-Host "2. Verify in OCI Console:"
Write-Host "   Observability & Management > OS Management Hub > Instances"
Write-Host "3. Re-run 'terraform apply' to update the Managed Instance Group"
Write-Host "=========================================="
