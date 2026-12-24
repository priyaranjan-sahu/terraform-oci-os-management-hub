#!/usr/bin/env bash
# =============================================================================
# OCI OS Management Hub - Instance Registration Script
# =============================================================================
# Enables the Oracle Cloud Agent (OCA) "OS Management Hub Agent" plugin
# on all Oracle Linux instances in a compartment, then registers them
# with the specified OSMH profile.
#
# OCI instances use Oracle Cloud Agent (OCA) - NOT osmh-agent.
# Registration is done by enabling the OCA "OS Management Hub Agent" plugin.
#
# Prerequisites:
#   - OCI CLI installed and configured
#   - Terraform has been applied (profile and IAM created)
#   - Instances are tagged with environment=dev (or your tag)
#
# Usage:
#   export COMPARTMENT_ID="ocid1.compartment.oc1..xxxxx"
#   export PROFILE_ID="<terraform output: profile_id>"
#   export REGION="us-ashburn-1"
#   bash scripts/register_instances.sh
# =============================================================================

set -euo pipefail

# Validate required environment variables
COMPARTMENT_ID="${COMPARTMENT_ID:?ERROR: Set COMPARTMENT_ID environment variable}"
PROFILE_ID="${PROFILE_ID:?ERROR: Set PROFILE_ID environment variable (from terraform output)}"
REGION="${REGION:-us-ashburn-1}"
INSTANCE_COMPARTMENT_ID="${INSTANCE_COMPARTMENT_ID:-$COMPARTMENT_ID}"
INSTANCE_IDS="${INSTANCE_IDS:-}"
OS_FAMILY="${OS_FAMILY:?ERROR: Set OS_FAMILY environment variable}"

echo "=========================================="
echo "OS Management Hub - Instance Registration"
echo "=========================================="
echo "Compartment: ${COMPARTMENT_ID}"
echo "Profile:     ${PROFILE_ID}"
echo "Region:      ${REGION}"
echo "Instance Compartment: ${INSTANCE_COMPARTMENT_ID}"
if [ -n "${INSTANCE_IDS}" ]; then
  echo "Specific IDs: Provided"
else
  echo "Specific IDs: None (Targeting all instances in compartment)"
fi
echo ""

# Check OCI CLI is available
if ! command -v oci &> /dev/null; then
  echo "ERROR: OCI CLI is not installed."
  echo "Install with: bash -c \"\$(curl -L https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)\""
  exit 1
fi

# Check jq is available
if ! command -v jq &> /dev/null; then
  echo "ERROR: jq is not installed. Install with: sudo dnf install -y jq"
  exit 1
fi

# -----------------------------------------------------------------------------
# Step 1: Discover Oracle Linux instances
# -----------------------------------------------------------------------------
echo "[1/5] Discovering RUNNING instances in compartment..."

if [ -n "${INSTANCE_IDS}" ]; then
  # Parse comma-separated list into JSON array format mimicking the OCI CLI output
  INSTANCES_JSON="["
  IFS=',' read -ra ID_ARRAY <<< "$INSTANCE_IDS"
  for i in "${!ID_ARRAY[@]}"; do
    ID="${ID_ARRAY[$i]}"
    # Trim whitespace safely
    ID=$(echo "$ID" | xargs)
    INSTANCES_JSON+="{\"id\":\"$ID\", \"name\":\"$ID\"}"
    if [ $i -lt $((${#ID_ARRAY[@]} - 1)) ]; then
      INSTANCES_JSON+=","
    fi
  done
  INSTANCES_JSON+="]"
else
  INSTANCES_JSON=$(oci compute instance list \
    --compartment-id "${INSTANCE_COMPARTMENT_ID}" \
    --lifecycle-state RUNNING \
    --region "${REGION}" \
    --all \
    --query "data[*].{id:id, name:\"display-name\"}" \
    --output json 2>/dev/null)
fi

INSTANCE_COUNT=$(echo "${INSTANCES_JSON}" | jq 'length')

if [ "${INSTANCE_COUNT}" -eq 0 ]; then
  echo "WARNING: No RUNNING instances found."
  exit 0
fi

echo "Found ${INSTANCE_COUNT} instance(s) to process."
echo ""

# -----------------------------------------------------------------------------
# Step 2: Enable OS Management Hub Agent plugin
# -----------------------------------------------------------------------------
echo "[2/5] Enabling OS Management Hub Agent plugin on instances..."

SUCCESS=0
FAILED=0
SKIPPED=0

for i in $(seq 0 $((INSTANCE_COUNT - 1))); do
  INSTANCE_ID=$(echo "${INSTANCES_JSON}" | jq -r ".[$i].id")
  INSTANCE_NAME=$(echo "${INSTANCES_JSON}" | jq -r ".[$i].name")

  echo "  Processing: ${INSTANCE_NAME} (${INSTANCE_ID})"

  # Get agent plugin list
  PLUGINS=$(oci instance-agent plugin list \
    --instanceagent-id "${INSTANCE_ID}" \
    --compartment-id "${INSTANCE_COMPARTMENT_ID}" \
    --region "${REGION}" \
    --query "data[?name == 'OS Management Hub Agent'].{name:name, status:status}" \
    --output json 2>/dev/null || echo "[]")

  PLUGIN_COUNT=$(echo "${PLUGINS}" | jq 'length')

  if [ "${PLUGIN_COUNT}" -eq 0 ]; then
    echo "    WARNING: OSMH plugin not found (OCA version may be < 1.40)"
    echo "    Install Oracle Cloud Agent 1.40+ on this instance."
    FAILED=$((FAILED + 1))
    continue
  fi

  PLUGIN_STATUS=$(echo "${PLUGINS}" | jq -r '.[0].status // "UNKNOWN"')
  echo "    Current plugin status: ${PLUGIN_STATUS}"

  if [ "${PLUGIN_STATUS}" == "RUNNING" ] || [ "${PLUGIN_STATUS}" == "ENABLED" ]; then
    echo "    Plugin already enabled. Skipping."
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  # Enable the plugin
  echo "    Enabling plugin..."
  # Use the standard compute update with agent-config JSON
  AGENT_CONFIG="{\"pluginsConfig\": [{\"name\": \"OS Management Hub Agent\", \"desiredState\": \"ENABLED\"}]}"
  
  if oci compute instance update \
    --instance-id "${INSTANCE_ID}" \
    --agent-config "${AGENT_CONFIG}" \
    --region "${REGION}" \
    --force 2>/dev/null; then
    echo "    Plugin update request sent successfully."
    SUCCESS=$((SUCCESS + 1))
  else
    echo "    WARNING: Failed to request plugin update."
    FAILED=$((FAILED + 1))
  fi
done

echo ""
echo "Plugin enablement: ${SUCCESS} enabled, ${SKIPPED} already running, ${FAILED} failed"
echo ""

# Wait for plugins to activate
if [ "${SUCCESS}" -gt 0 ]; then
  echo "[3/5] Waiting up to 10 minutes for plugins to activate and instances to register..."
  max_wait_seconds=600  # 10 minutes
  check_interval=30     # Check every 30 seconds
  elapsed=0
  
  while [ $elapsed -lt $max_wait_seconds ]; do
    sleep $check_interval
    elapsed=$((elapsed + check_interval))
    
    # Check for managed instances to see if registration is progressing
    MANAGED_JSON=$(oci os-management-hub managed-instance list \
      --compartment-id "${COMPARTMENT_ID}" \
      --region "${REGION}" \
      --all \
      --query "data.items[*].{id:id}" \
      --output json 2>/dev/null || echo "[]")
    
    if [ "${MANAGED_JSON}" != "[]" ]; then
      managed_count=$(echo "${MANAGED_JSON}" | jq 'length')
      if [ "${managed_count}" -ge "${SUCCESS}" ]; then  # At least as many as we enabled
        echo "  Detected ${managed_count} managed instances after ${elapsed} seconds"
        break
      fi
    fi
    echo "  Waited ${elapsed} seconds... (${managed_count:-0} managed instances found so far)"
  done
else
  echo "[3/5] No new plugins to activate."
fi

# -----------------------------------------------------------------------------
# Step 4: Attach profile to registered instances
# -----------------------------------------------------------------------------
echo "[4/5] Attaching registration profile to managed instances..."

# Query OSMH managed instances
MANAGED_JSON=$(oci os-management-hub managed-instance list \
  --compartment-id "${COMPARTMENT_ID}" \
  --os-family "${OS_FAMILY}" \
  --region "${REGION}" \
  --all \
  --query "data.items[*].{id:id, name:\"display-name\", status:status}" \
  --output json 2>/dev/null || echo "[]")

MANAGED_COUNT=$(echo "${MANAGED_JSON}" | jq 'length')

if [ "${MANAGED_COUNT}" -eq 0 ]; then
  echo "WARNING: No OSMH managed instances found yet."
  echo "Instances may still be registering. Wait 10 minutes and check:"
  echo "  oci os-management-hub managed-instance list --compartment-id ${COMPARTMENT_ID}"
  echo ""
else
  ATTACH_SUCCESS=0
  ATTACH_SKIP=0

  for i in $(seq 0 $((MANAGED_COUNT - 1))); do
    MANAGED_ID=$(echo "${MANAGED_JSON}" | jq -r ".[$i].id")
    MANAGED_NAME=$(echo "${MANAGED_JSON}" | jq -r ".[$i].name")
    MANAGED_STATUS=$(echo "${MANAGED_JSON}" | jq -r ".[$i].status")

    echo "  ${MANAGED_NAME}: status=${MANAGED_STATUS}"

    # Attach profile
    if oci os-management-hub managed-instance attach-profile \
      --managed-instance-id "${MANAGED_ID}" \
      --profile-id "${PROFILE_ID}" \
      --region "${REGION}" 2>/dev/null; then
      echo "    Profile attached."
      ATTACH_SUCCESS=$((ATTACH_SUCCESS + 1))
    else
      echo "    Profile may already be attached or attachment failed."
      ATTACH_SKIP=$((ATTACH_SKIP + 1))
    fi
  done

  echo ""
  echo "Profile attachment: ${ATTACH_SUCCESS} attached, ${ATTACH_SKIP} skipped"
fi

# -----------------------------------------------------------------------------
# Step 5: Summary
# -----------------------------------------------------------------------------
echo ""
echo "[5/5] Summary:"
echo "  Instances found:        ${INSTANCE_COUNT}"
echo "  Plugins enabled:        ${SUCCESS}"
echo "  Plugins already running:${SKIPPED}"
echo "  Plugin failures:        ${FAILED}"
echo "  OSMH managed instances: ${MANAGED_COUNT}"
echo ""
echo "=========================================="
echo "Registration complete."
echo ""
echo "Next steps:"
echo "1. Wait 5-10 minutes for registration to complete"
echo "2. Verify in OCI Console:"
echo "   Observability & Management > OS Management Hub > Instances"
echo "3. Re-run 'terraform apply' to update the Managed Instance Group"
echo "   with the newly registered OSMH instances."
echo "=========================================="
