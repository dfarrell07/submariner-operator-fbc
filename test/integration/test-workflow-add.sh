#!/bin/bash
#
# test-workflow-add.sh - Integration test for ADD scenario
#
# Scenario: First release of a new Submariner minor version (e.g., 0.24.0).
# Creates a new upgrade channel and bundle entry from scratch.
#
# Why it matters: New Y-stream releases require creating new channels with proper
# skipRange and upgrade paths. Without this, users cannot upgrade to new versions.
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

cd "${REPO_ROOT_DIR}"

echo ""
echo "=== Integration Test: ADD Workflow ==="
echo ""

# Setup: Copy fixture to catalog-template.yaml
cp test/fixtures/fixture-0-21.yaml catalog-template.yaml

#------------------------------------------------------------------------------
# Mocks
#------------------------------------------------------------------------------

oc() {
  case "$1" in
    get)
      if [[ "$2" == "snapshots" ]]; then
        echo "submariner-0-24-xyz789	push"
      elif [[ "$2" == "snapshot" ]]; then
        shift 2
        local output_format=""
        while [[ $# -gt 0 ]]; do
          case "$1" in
            -o) output_format="$2"; shift 2 ;;
            -n) shift 2 ;;
            *) shift ;;
          esac
        done
        case "$output_format" in
          *test*appstudio*)
            echo '[{"scenario":"submariner-fbc-4-20-operator","status":"TestPassed"}]' ;;
          jsonpath=*)
            echo "quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-24@sha256:fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210" ;;
          *)
            return 0 ;;
        esac
      fi
      ;;
  esac
}
export -f oc

MOCK_BIN_DIR="/tmp/submariner-fbc-test-bin-$$"
mkdir -p "$MOCK_BIN_DIR"

cat > "$MOCK_BIN_DIR/skopeo" <<'EOF'
#!/bin/bash
echo "$@" | grep -q "submariner-bundle-0-24" && exit 1
exit 0
EOF
chmod +x "$MOCK_BIN_DIR/skopeo"

cat > "$MOCK_BIN_DIR/timeout" <<'EOF'
#!/bin/bash
shift
exec "$@"
EOF
chmod +x "$MOCK_BIN_DIR/timeout"

export PATH="$MOCK_BIN_DIR:$PATH"

make() {
  case "$1" in
    build-catalogs)
      mkdir -p catalog-4-{14,15,16,17,18,19,20,21}/{bundles,channels}
      for v in 14 15 16 17 18 19 20 21; do
        cat > "catalog-4-$v/bundles/bundle-v0.24.0.yaml" <<BUNDLE
schema: olm.bundle
name: submariner.v0.24.0
image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-24@sha256:fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210
BUNDLE
      done
      ;;
    validate-catalogs) ;;
    opm)
      mkdir -p bin
      echo -e '#!/bin/bash\nexit 0' > bin/opm
      chmod +x bin/opm
      ;;
    *) command make "$@" ;;
  esac
}
export -f make

#------------------------------------------------------------------------------
# Test
#------------------------------------------------------------------------------

echo "Running ADD workflow for new version 0.24.0..."
echo ""

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.24.0")' catalog-template.yaml | grep -q "submariner.v0.24.0"; then
  echo "ERROR: Version 0.24.0 already exists in catalog!"
  exit 1
fi

echo "✓ Confirmed 0.24.0 doesn't exist yet"
echo ""

PATH="$MOCK_BIN_DIR:$PATH" VERSION=0.24.0 SNAPSHOT=submariner-0-24-xyz789 ./scripts/update-bundle.sh --version 0.24.0 --snapshot submariner-0-24-xyz789

#------------------------------------------------------------------------------
# Verify
#------------------------------------------------------------------------------

echo ""
echo "Verifying results..."
echo ""

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.24.0")' catalog-template.yaml | grep -q "submariner.v0.24.0"; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Bundle added to catalog-template.yaml"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle not found in catalog-template.yaml"
fi

BUNDLE_SHA=$(yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.24.0") | .image' catalog-template.yaml | grep -oP 'sha256:\K[a-f0-9]{64}')

if [ "$BUNDLE_SHA" = "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Bundle has correct SHA"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle has incorrect SHA"
fi

if yq eval '.entries[] | select(.schema == "olm.channel" and .name == "stable-0.24")' catalog-template.yaml | grep -q "stable-0.24"; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Channel stable-0.24 exists"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Channel stable-0.24 not found"
fi

CHANNEL_ENTRY=$(yq eval '.entries[] | select(.schema == "olm.channel" and .name == "stable-0.24") | .entries[] | select(.name == "submariner.v0.24.0")' catalog-template.yaml)

if [ -n "$CHANNEL_ENTRY" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Bundle added to channel"

  SKIP_RANGE=$(echo "$CHANNEL_ENTRY" | yq eval '.skipRange' -)
  if [[ "$SKIP_RANGE" == *">=0.18.0"* ]] || [[ "$SKIP_RANGE" == *">=0.21.0"* ]] || [[ "$SKIP_RANGE" == *">=0.23.0"* ]] || [[ "$SKIP_RANGE" == *">=0.24.0"* ]]; then
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ skipRange is set: $SKIP_RANGE"
  else
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ skipRange is incorrect: $SKIP_RANGE"
  fi
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle not in channel"
fi

DEFAULT_CHANNEL=$(yq eval '.entries[] | select(.schema == "olm.package") | .defaultChannel' catalog-template.yaml)

if [ "$DEFAULT_CHANNEL" = "stable-0.23" ] || [ "$DEFAULT_CHANNEL" = "stable-0.24" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ defaultChannel is: $DEFAULT_CHANNEL"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ defaultChannel is: $DEFAULT_CHANNEL"
fi

CATALOGS_FOUND=0
for v in 14 15 16 17 18 19 20 21; do
  [ -d "catalog-4-$v" ] && CATALOGS_FOUND=$((CATALOGS_FOUND + 1))
done

if [ "$CATALOGS_FOUND" -eq 8 ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ All 8 catalogs rebuilt"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Only $CATALOGS_FOUND catalogs found (expected 8)"
fi

#------------------------------------------------------------------------------
# Cleanup
#------------------------------------------------------------------------------

rm -rf "$MOCK_BIN_DIR"
./scripts/reset-test-environment.sh > /dev/null 2>&1

#------------------------------------------------------------------------------
# Summary
#------------------------------------------------------------------------------

echo ""
echo "=================================="
echo "Test Summary:"
echo "  Total:  $TESTS_RUN"
echo "  Passed: $TESTS_PASSED"
echo "  Failed: $TESTS_FAILED"
echo ""

if [ "$TESTS_FAILED" -gt 0 ]; then
  echo "FAILED: ADD workflow test"
  exit 1
fi

echo "[SUCCESS] ADD workflow test passed"
