#!/bin/bash
#
# test-workflow-update.sh - Integration test for UPDATE scenario
#
# Scenario: Konflux rebuilds an existing bundle version with a new image SHA.
# This happens when the bundle manifest or operator code changes but the
# Submariner version stays the same (e.g., 0.21.2 rebuilt with security patch).
#
# Why it matters: The FBC must track the latest bundle SHA to ensure operators
# install the most recent build. This is the most common scenario (~40% of updates).
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

cd "${REPO_ROOT_DIR}"

echo ""
echo "=== Integration Test: UPDATE Workflow ==="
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
        echo "submariner-0-21-abc123	push"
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
            echo "quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890" ;;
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
        cat > "catalog-4-$v/bundles/bundle-v0.21.2.yaml" <<BUNDLE
schema: olm.bundle
name: submariner.v0.21.2
image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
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

echo "Running UPDATE workflow for version 0.21.2..."
echo ""

ORIGINAL_SHA=$(yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.2") | .image' catalog-template.yaml | grep -oP 'sha256:\K[a-f0-9]{64}')
echo "Original SHA: ${ORIGINAL_SHA:0:12}..."
echo "New SHA:      abc123def456..."
echo ""

VERSION=0.21.2 SNAPSHOT=submariner-0-21-abc123 ./scripts/update-bundle.sh --version 0.21.2 --snapshot submariner-0-21-abc123

#------------------------------------------------------------------------------
# Verify
#------------------------------------------------------------------------------

echo ""
echo "Verifying results..."
echo ""

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

NEW_SHA=$(yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.2") | .image' catalog-template.yaml | grep -oP 'sha256:\K[a-f0-9]{64}')

if [ "$NEW_SHA" = "abc123def4567890abc123def4567890abc123def4567890abc123def4567890" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Bundle SHA updated in catalog-template.yaml"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle SHA not updated correctly"
fi

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.2")' catalog-template.yaml | grep -q "submariner.v0.21.2"; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Bundle entry exists"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle entry missing"
fi

CHANNEL_ENTRY=$(yq eval '.entries[] | select(.schema == "olm.channel" and .name == "stable-0.21") | .entries[] | select(.name == "submariner.v0.21.2")' catalog-template.yaml)

if [ -n "$CHANNEL_ENTRY" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Channel entry preserved"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Channel entry missing"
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

if [ -f "catalog-4-20/bundles/bundle-v0.21.2.yaml" ]; then
  BUILT_SHA=$(yq eval '.image' catalog-4-20/bundles/bundle-v0.21.2.yaml | grep -oP 'sha256:\K[a-f0-9]{64}')
  if [ "$BUILT_SHA" = "abc123def4567890abc123def4567890abc123def4567890abc123def4567890" ]; then
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ Built catalog contains updated SHA"
  else
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ Built catalog has wrong SHA"
  fi
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Bundle not found in built catalog"
fi

#------------------------------------------------------------------------------
# Cleanup
#------------------------------------------------------------------------------

[ -n "${MOCK_BIN_DIR:-}" ] && rm -rf "$MOCK_BIN_DIR"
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
  echo "FAILED: UPDATE workflow test"
  exit 1
fi

echo "[SUCCESS] UPDATE workflow test passed"
