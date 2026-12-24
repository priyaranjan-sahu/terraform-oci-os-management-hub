# =============================================================================
# OCI OS Management Hub - Instance Registration Script (PowerShell)
# =============================================================================
# Enables the Oracle Cloud Agent (OCA) "OS Management Hub Agent" plugin
# on target Oracle Linux instances, waits for their OSMH managed-instance
# records, and attaches the specified registration profile.
#
# Prerequisites:
#   - OCI CLI installed and configured
#   - Terraform has been applied far enough to create the IAM policy and
#     registration profile (Terraform local-exec runs this after profile creation)
#
# Usage:
#   $env:COMPARTMENT_ID = "ocid1.compartment.oc1..xxxxx"
#   $env:PROFILE_ID = "<terraform output: profile_id>"
#   $env:REGION = "us-ashburn-1"
#   $env:INSTANCE_COMPARTMENT_ID = "ocid1.compartment.oc1..xxxxx"
#   $env:OS_FAMILY = "ORACLE_LINUX_9"
#   $env:INSTANCE_IDS = "ocid1.instance.oc1..aaa,ocid1.instance.oc1..bbb" # optional
#   .\blueprint\scripts\register_instances.ps1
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
Write-Host "Compartment:          $CompartmentId"
Write-Host "Profile:              $ProfileId"
Write-Host "Region:               $Region"
Write-Host "Instance Compartment: $InstanceCompartmentId"
if (-Not [string]::IsNullOrEmpty($InstanceIds)) {
    Write-Host "Specific IDs:         Provided"
}
else {
    Write-Host "Specific IDs:         None (targeting all RUNNING instances in compartment)"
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

# -----------------------------------------------------------------------------
# Step 1: Discover target instances and their display names
# -----------------------------------------------------------------------------
Write-Host "[1/5] Discovering target instances..."

$instances = @()

if (-Not [string]::IsNullOrEmpty($InstanceIds)) {
    foreach ($rawId in $InstanceIds.Split(',')) {
        $id = $rawId.Trim()
        if ([string]::IsNullOrEmpty($id)) { continue }

        $name = ""
        try {
            $name = (& oci compute instance get --instance-id $id --region $Region --query 'data."display-name"' --raw-output 2>$null | Out-String).Trim()
        }
        catch {
            $name = ""
        }
        if ([string]::IsNullOrEmpty($name)) { $name = $id }

        $instances += [PSCustomObject]@{ id = $id; name = $name }
    }
}
else {
    $instancesJson = & oci compute instance list `
        --compartment-id $InstanceCompartmentId `
        --lifecycle-state RUNNING `
        --region $Region `
        --all `
        --output json 2>$null

    if (-Not [string]::IsNullOrWhiteSpace($instancesJson)) {
        $parsed = $instancesJson | ConvertFrom-Json
        foreach ($item in @($parsed.data)) {
            if ($null -eq $item) { continue }
            $instances += [PSCustomObject]@{
                id   = $item.id
                name = $item.'display-name'
            }
        }
    }
}

$instanceCount = @($instances).Count

if ($instanceCount -eq 0) {
    Write-Host "WARNING: No RUNNING instances found for the requested target."
    exit 0
}

$targetNames = @($instances | ForEach-Object { $_.name } | Select-Object -Unique)

Write-Host "Found $instanceCount instance(s) to process."
Write-Host ""

function Get-TargetManagedInstances {
    $raw = & oci os-management-hub managed-instance list `
        --compartment-id $CompartmentId `
        --region $Region `
        --all `
        --output json 2>$null

    $result = @()
    if (-Not [string]::IsNullOrWhiteSpace($raw)) {
        $parsed = $raw | ConvertFrom-Json
        $items = @()
        if ($parsed -and $parsed.data -and $parsed.data.items) {
            $items = @($parsed.data.items)
        }
        foreach ($item in $items) {
            if ($null -eq $item) { continue }
            if ($targetNames -contains $item.'display-name') {
                $result += [PSCustomObject]@{
                    id     = $item.id
                    name   = $item.'display-name'
                    status = $item.status
                }
            }
        }
    }
    return @($result)
}

# -----------------------------------------------------------------------------
# Step 2: Enable OSMH plugin
# -----------------------------------------------------------------------------
Write-Host "[2/5] Enabling OS Management Hub Agent plugin..."

$success = 0
$failed = 0
$skipped = 0

foreach ($instance in $instances) {
    Write-Host "  Processing: $($instance.name) ($($instance.id))"

    # Get agent plugin list
    $pluginsJson = & oci instance-agent plugin list `
        --instanceagent-id "$($instance.id)" `
        --compartment-id "$InstanceCompartmentId" `
        --region "$Region" `
        --output json 2>$null

    $pluginFound = $false
    $pluginStatus = "UNKNOWN"

    if (-Not [string]::IsNullOrWhiteSpace($pluginsJson)) {
        $pluginsParsed = $pluginsJson | ConvertFrom-Json
        if ($pluginsParsed -and $pluginsParsed.data) {
            foreach ($p in @($pluginsParsed.data)) {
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

    & oci compute instance update --instance-id "$($instance.id)" --agent-config "file://$tempFile" --region "$Region" --force 2>&1 | Out-Null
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

# Step 3: Wait for activation and target managed-instance records
$managedCount = 0
if (($success + $skipped) -gt 0) {
    Write-Host "[3/5] Waiting up to 10 minutes for plugins to activate and target instances to register..."
    $maxWaitSeconds = 600
    $checkInterval = 30
    $elapsed = 0
    $expectedCount = $success + $skipped

    while ($elapsed -lt $maxWaitSeconds) {
        Start-Sleep -Seconds $checkInterval
        $elapsed += $checkInterval

        $targetManaged = @(Get-TargetManagedInstances)
        $managedCount = $targetManaged.Count

        if ($managedCount -ge $expectedCount) {
            Write-Host "  Detected $managedCount target managed instance(s) after $elapsed seconds"
            break
        }
        Write-Host "  Waited $elapsed seconds... ($managedCount/$expectedCount target managed instances found so far)"
    }
}
else {
    Write-Host "[3/5] No new plugins to activate."
}

# Step 4: Attach profile to matching target managed instances
Write-Host "[4/5] Attaching registration profile to target managed instances..."

$managedInstances = @(Get-TargetManagedInstances)
$managedCount = $managedInstances.Count
$attachSuccess = 0
$attachSkip = 0

if ($managedCount -eq 0) {
    Write-Host "WARNING: No target OSMH managed instances found yet."
    Write-Host ""
    Write-Host "TROUBLESHOOTING:"
    Write-Host "1. Verify Oracle Cloud Agent version is >= 1.40 on the instances"
    Write-Host "   SSH into instances and run: sudo oracle-cloud-agent --version"
    Write-Host "2. Check OSMH agent plugin status:"
    Write-Host "   sudo oracle-cloud-agent plugin status --name 'OS Management Hub Agent'"
    Write-Host "3. If plugin is missing, update OCA:"
    Write-Host "   sudo dnf update oracle-cloud-agent -y"
    Write-Host "   sudo systemctl restart oracle-cloud-agent"
    Write-Host "4. Verify the dynamic group and OSMH policy in OCI"
    Write-Host "5. Wait 10-15 minutes and re-run 'terraform apply'"
}
else {
    foreach ($managed in $managedInstances) {
        Write-Host "  $($managed.name): status=$($managed.status)"

        & oci os-management-hub managed-instance attach-profile `
            --managed-instance-id "$($managed.id)" `
            --profile-id "$ProfileId" `
            --region "$Region" 2>$null | Out-Null

        if ($LASTEXITCODE -eq 0) {
            Write-Host "    Profile attached."
            $attachSuccess++
        }
        else {
            Write-Host "    Profile may already be attached or attachment failed."
            $attachSkip++
        }
    }
}

# Step 5: Summary
$missingCount = [Math]::Max(0, $instanceCount - $managedCount)

Write-Host ""
Write-Host "[5/5] Summary:"
Write-Host "  Target instances:        $instanceCount"
Write-Host "  Plugins enabled:         $success"
Write-Host "  Plugins already running: $skipped"
Write-Host "  Plugin failures:         $failed"
Write-Host "  Target managed instances: $managedCount"
Write-Host "  Missing target records:  $missingCount"
Write-Host "  Profile attach calls:    $attachSuccess attached, $attachSkip skipped/failed"
Write-Host ""
Write-Host "=========================================="

if ($failed -gt 0 -or $missingCount -gt 0) {
    Write-Host "ERROR: Registration did not complete for all target instances."
    Write-Host "Check plugin status, IAM policy, and network access to OCI services."
    exit 1
}

Write-Host "Registration complete for all target instances."
Write-Host "Re-run 'terraform apply' to refresh the managed instance group if needed."
Write-Host "=========================================="
