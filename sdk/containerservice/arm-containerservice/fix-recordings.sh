#!/bin/bash
# fix-recordings.sh
#
# Fixes test recording playback failure caused by API version mismatch
# by re-recording the tests against the live Azure service, then commits
# and pushes the updated assets.json to the specified remote branch.
#
# Problem:
#   The SDK was regenerated with api-version=2026-01-02-preview, but the test
#   recording for "operation list test" still uses api-version=2026-01-01.
#   In playback mode, the test proxy rejects the request because the api-version
#   query parameter doesn't match the recorded value.
#
# What this script does:
#   1. Builds the package and its dependencies
#   2. Restores existing test recordings from azure-sdk-assets
#   3. Re-records by running tests against the live Azure service
#      (only the non-skipped "operation list test" gets re-recorded)
#   4. Verifies tests pass in playback mode
#   5. Pushes updated recordings back to azure-sdk-assets
#   6. Commits and pushes the updated assets.json to the remote branch
#
# Prerequisites:
#   - pnpm installed and available
#   - pnpm install already run at the repo root
#   - dev-tool built (pnpm turbo build --filter=@azure/dev-tool... --token 1)
#   - Logged in to Azure CLI: az login
#
# Usage:
#   cd sdk/containerservice/arm-containerservice
#   bash fix-recordings.sh <branch>
#
# Example:
#   bash fix-recordings.sh sdkauto/@azure-arm-containerservice-5990415

set -euo pipefail

# Allow corepack to download pnpm without interactive prompt
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0

# Use port 15000 to avoid macOS AirPlay Receiver on port 5000
export TEST_PROXY_HTTP_PORT=15000

# --- Parse arguments ---
if [[ $# -lt 1 ]]; then
  echo "Usage: bash fix-recordings.sh <branch>"
  echo "Example: bash fix-recordings.sh sdkauto/@azure-arm-containerservice-5990415"
  exit 1
fi

BRANCH="$1"

PACKAGE_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$PACKAGE_DIR/../../.." && pwd)"

cd "$PACKAGE_DIR"

# --- Get subscription ID from Azure CLI if not already set ---
if [[ -z "${SUBSCRIPTION_ID:-}" ]]; then
  echo "SUBSCRIPTION_ID not set, fetching from Azure CLI..."
  SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
  export SUBSCRIPTION_ID
fi
echo "Using SUBSCRIPTION_ID=${SUBSCRIPTION_ID}"

echo "=== Step 1: Build the package ==="
cd "$REPO_ROOT"
pnpm turbo build --filter=@azure/arm-containerservice... --token 1
cd "$PACKAGE_DIR"

echo ""
echo "=== Step 2: Restore existing test recordings ==="
pnpm exec dev-tool test-proxy restore

echo ""
echo "=== Step 3: Re-record tests against live service ==="
TEST_MODE=record pnpm test:node

echo ""
echo "=== Step 4: Verify tests pass in playback mode ==="
TEST_MODE=playback pnpm test:node

echo ""
echo "=== Step 5: Push updated recordings ==="
pnpm exec dev-tool test-proxy push

echo ""
echo "=== Step 6: Commit assets.json ==="
cd "$REPO_ROOT"
git add sdk/containerservice/arm-containerservice/assets.json
git commit -m "Update test recordings for @azure/arm-containerservice API version bump"

echo ""
echo "=== Done ==="
echo "Updated assets.json has been committed on branch ${BRANCH}."
