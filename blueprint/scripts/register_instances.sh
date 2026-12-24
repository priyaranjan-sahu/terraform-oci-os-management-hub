#!/usr/bin/env bash
# =============================================================================
# OCI OS Management Hub - Instance Registration Script
# =============================================================================
# Enables the Oracle Cloud Agent (OCA) "OS Management Hub Agent" plugin
# on the target Oracle Linux instances, waits for their OSMH managed-instance
# records, and attaches the specified registration profile.
#
# OCI instances use Oracle Cloud Agent (OCA) - NOT osmh-agent.
# Registration is done by enabling the OCA "OS Management Hub Agent" plugin
# and attaching a registration profile to the resulting managed instances.
#
# Prerequisites:
#   - OCI CLI installed and configured
#   - jq installed
#   - Terraform has been applied far enough to create the IAM policy and
#     registration profile (Terraform local-exec runs this after profile creation)
#
# Usage:
#   export COMPARTMENT_ID="ocid1.compartment.oc1..xxxxx"
#   export PROFILE_ID="<terraform output: profile_id>"
#   export REGION="us-ashburn-1"
#   export INSTANCE_COMPARTMENT_ID="ocid1.compartment.oc1..xxxxx"
#   export OS_FAMILY="ORACLE_LINUX_9"
#   export INSTANCE_IDS="ocid1.instance.oc1..aaa,ocid1.instance.oc1..bbb" # optional
#   bash blueprint/scripts/register_instances.sh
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
echo "Compartment:          ${COMPARTMENT_ID}"
echo "Profile:              ${PROFILE_ID}"
echo "Region:               ${REGION}"
echo "Instance Compartment: ${INSTANCE_COMPARTMENT_ID}"
if [ -n "${INSTANCE_IDS}" ]; then
  echo "Specific IDs:         Provided"
else
  echo "Specific IDs:         None (targeting all RUNNING instances in compartment)"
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
# Step 1: Discover target Oracle Linux instances and their display names
# -----------------------------------------------------------------------------
echo "[1/5] Discovering target instances..."

if [ -n "${INSTANCE_IDS}" ]; then
  TARGET_INSTANCES_JSON="[]"
  IFS=',' read -ra ID_ARRAY <<< "$INSTANCE_IDS"
  for raw_id in "${ID_ARRAY[@]}"; do
    INSTANCE_ID=$(printf '%s' "$raw_id" | xargs)
    [ -z "${INSTANCE_ID}" ] && continue

    INSTANCE_NAME=$(oci compute instance get \
      --instance-id "${INSTANCE_ID}" \
      --region "${REGION}" \
      --query 'data."display-name"' \
      --raw-output 2>/dev/null || true)
    [ -z "${INSTANCE_NAME}" ] && INSTANCE_NAME="${INSTANCE_ID}"

    TARGET_INSTANCES_JSON=$(jq \
      --arg id "${INSTANCE_ID}" \
      --arg name "${INSTANCE_NAME}" \
      '. + [{id: $id, name: $name}]' <<< "${TARGET_INSTANCES_JSON}")
  done
else
  TARGET_INSTANCES_JSON=$(oci compute instance list \
    --compartment-id "${INSTANCE_COMPARTMENT_ID}" \
    --lifecycle-state RUNNING \
    --region "${REGION}" \
    --all \
    --query "data[*].{id:id, name:\"display-name\"}" \
    --output json 2>/dev/null || echo "[]")
  [ -z "${TARGET_INSTANCES_JSON}" ] && TARGET_INSTANCES_JSON="[]"
fi

INSTANCE_COUNT=$(jq 'length' <<< "${TARGET_INSTANCES_JSON}")
TARGET_NAMES_JSON=$(jq '[.[].name]' <<< "${TARGET_INSTANCES_JSON}")

if [ "${INSTANCE_COUNT}" -eq 0 ]; then
  echo "WARNING: No RUNNING instances found for the requested target."
  exit 0
fi

echo "Found ${INSTANCE_COUNT} instance(s) to process."
echo ""

# Helper: list OSMH managed instances whose display name is in our target set.
list_target_managed_instances() {
  local raw
  raw=$(oci os-management-hub managed-instance list \
    --compartment-id "${COMPARTMENT_ID}" \
    --region "${REGION}" \
    --all \
    --output json 2>/dev/null || echo '{"data":{"items":[]}}')
  [ -z "${raw}" ] && raw='{"data":{"items":[]}}'

  jq --argjson names "${TARGET_NAMES_JSON}" \
    '[((.data.items) // [])[] |
      select((.["display-name"] // "") as $d | $names | index($d)) |
      {id: .id, name: .["display-name"], status: .status}]' <<< "${raw}"
}

# -----------------------------------------------------------------------------
# Step 2: Enable OS Management Hub Agent plugin
# -----------------------------------------------------------------------------
echo "[2/5] Enabling OS Management Hub Agent plugin on instances..."

SUCCESS=0
FAILED=0
SKIPPED=0

for i in $(seq 0 $((INSTANCE_COUNT - 1))); do
  INSTANCE_ID=$(printf '%s' "${TARGET_INSTANCES_JSON}" | jq -r ".[$i].id")
  INSTANCE_NAME=$(printf '%s' "${TARGET_INSTANCES_JSON}" | jq -r ".[$i].name")

  echo "  Processing: ${INSTANCE_NAME} (${INSTANCE_ID})"

  # Get agent plugin list
  PLUGINS=$(oci instance-agent plugin list \
    --instanceagent-id "${INSTANCE_ID}" \
    --compartment-id "${INSTANCE_COMPARTMENT_ID}" \
    --region "${REGION}" \
    --query "data[?name == 'OS Management Hub Agent'].{name:name, status:status}" \
    --output json 2>/dev/null || echo "[]")

  PLUGIN_COUNT=$(jq 'length' <<< "${PLUGINS}")

  if [ "${PLUGIN_COUNT}" -eq 0 ]; then
    echo "    WARNING: OSMH plugin not found (OCA version may be < 1.40)"
    echo "    Install Oracle Cloud Agent 1.40+ on this instance."
    FAILED=$((FAILED + 1))
    continue
  fi

  PLUGIN_STATUS=$(printf '%s' "${PLUGINS}" | jq -r '.[0].status // "UNKNOWN"')
  echo "    Current plugin status: ${PLUGIN_STATUS}"

  if [ "${PLUGIN_STATUS}" == "RUNNING" ] || [ "${PLUGIN_STATUS}" == "ENABLED" ]; then
    echo "    Plugin already enabled. Skipping."
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  # Enable the plugin
  echo "    Enabling plugin..."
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

# Wait for plugins to activate and target managed instances to appear
if [ "$((SUCCESS + SKIPPED))" -gt 0 ]; then
  echo "[3/5] Waiting up to 10 minutes for plugins to activate and target instances to register..."
  max_wait_seconds=600
  check_interval=30
  elapsed=0
  EXPECTED_COUNT=$((SUCCESS + SKIPPED))
  MANAGED_COUNT=0

  while [ "${elapsed}" -lt "${max_wait_seconds}" ]; do
    sleep "${check_interval}"
    elapsed=$((elapsed + check_interval))

    MANAGED_JSON=$(list_target_managed_instances)
    MANAGED_COUNT=$(printf '%s' "${MANAGED_JSON}" | jq 'length')

    if [ "${MANAGED_COUNT}" -ge "${EXPECTED_COUNT}" ]; then
      echo "  Detected ${MANAGED_COUNT} target managed instance(s) after ${elapsed} seconds"
      break
    fi
    echo "  Waited ${elapsed} seconds... (${MANAGED_COUNT}/${EXPECTED_COUNT} target managed instances found so far)"
  done
else
  echo "[3/5] No new plugins to activate."
fi

# -----------------------------------------------------------------------------
# Step 4: Attach profile to matching target managed instances
# -----------------------------------------------------------------------------
echo "[4/5] Attaching registration profile to target managed instances..."

MANAGED_JSON=$(list_target_managed_instances)
MANAGED_COUNT=$(printf '%s' "${MANAGED_JSON}" | jq 'length')
ATTACH_SUCCESS=0
ATTACH_SKIP=0

if [ "${MANAGED_COUNT}" -eq 0 ]; then
  echo "WARNING: No target OSMH managed instances found yet."
  echo "Instances may still be registering. Wait 10 minutes and check:"
  echo "  oci os-management-hub managed-instance list --compartment-id ${COMPARTMENT_ID}"
  echo ""
else
  for i in $(seq 0 $((MANAGED_COUNT - 1))); do
    MANAGED_ID=$(printf '%s' "${MANAGED_JSON}" | jq -r ".[$i].id")
    MANAGED_NAME=$(printf '%s' "${MANAGED_JSON}" | jq -r ".[$i].name")
    MANAGED_STATUS=$(printf '%s' "${MANAGED_JSON}" | jq -r ".[$i].status")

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
fi

# -----------------------------------------------------------------------------
# Step 5: Summary
# -----------------------------------------------------------------------------
MISSING_COUNT=$((INSTANCE_COUNT - MANAGED_COUNT))
if [ "${MISSING_COUNT}" -lt 0 ]; then
  MISSING_COUNT=0
fi

echo ""
echo "[5/5] Summary:"
echo "  Target instances:        ${INSTANCE_COUNT}"
echo "  Plugins enabled:         ${SUCCESS}"
echo "  Plugins already running: ${SKIPPED}"
echo "  Plugin failures:         ${FAILED}"
echo "  Target managed instances:${MANAGED_COUNT}"
echo "  Missing target records:  ${MISSING_COUNT}"
echo "  Profile attach calls:    ${ATTACH_SUCCESS} attached, ${ATTACH_SKIP} skipped/failed"
echo ""
echo "=========================================="

if [ "${FAILED}" -gt 0 ] || [ "${MISSING_COUNT}" -gt 0 ]; then
  echo "ERROR: Registration did not complete for all target instances."
  echo "Check plugin status, IAM policy, and network access to OCI services."
  exit 1
fi

echo "Registration complete for all target instances."
echo "Re-run 'terraform apply' to refresh the managed instance group if needed."
echo "=========================================="
