#!/bin/bash
#
# test-workflow-replace.sh - Integration test for REPLACE scenario
#
# Scenario: A released version has critical bugs and must be skipped in the
# upgrade path. The next version (e.g., 0.21.3) replaces the broken one (0.21.2)
# by updating skipRange to jump over it.
#
# Why it matters: Prevents users from installing broken versions while preserving
# upgrade continuity. The broken version is removed from the catalog entirely.
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

cd "${REPO_ROOT_DIR}"

echo ""
echo "=== Integration Test: REPLACE Workflow ==="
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
        echo "submariner-0-21-def456	push"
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
            echo "quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:1112223334445556667778889990000aaabbbcccdddeeefff000111222333444" ;;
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
echo "$@" | grep -q "submariner-bundle-0-21" && exit 1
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
      # Remove old catalogs and create new ones
      rm -rf catalog-4-{14,15,16,17,18,19,20,21}
      mkdir -p catalog-4-{14,15,16,17,18,19,20,21}/{bundles,channels}
      for v in 14 15 16 17 18 19 20 21; do
        cat > "catalog-4-$v/bundles/bundle-v0.21.3.yaml" <<BUNDLE
schema: olm.bundle
name: submariner.v0.21.3
image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:1112223334445556667778889990000aaabbbcccdddeeefff000111222333444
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

echo "Running REPLACE workflow: 0.21.3 replaces 0.21.2..."
echo ""

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.2")' catalog-template.yaml | grep -q "submariner.v0.21.2"; then
  echo "✓ Old version 0.21.2 exists"
else
  echo "ERROR: Old version 0.21.2 doesn't exist!"
  exit 1
fi

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.3")' catalog-template.yaml | grep -q "submariner.v0.21.3"; then
  echo "ERROR: New version 0.21.3 already exists!"
  exit 1
fi

echo "✓ New version 0.21.3 doesn't exist yet"
echo ""

PATH="$MOCK_BIN_DIR:$PATH" VERSION=0.21.3 REPLACE=0.21.2 SNAPSHOT=submariner-0-21-def456 ./scripts/update-bundle.sh --version 0.21.3 --snapshot submariner-0-21-def456 --replace 0.21.2

#------------------------------------------------------------------------------
# Verify
#------------------------------------------------------------------------------

echo ""
echo "Verifying results..."
echo ""

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.2")' catalog-template.yaml | grep -q "submariner.v0.21.2"; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Old bundle 0.21.2 still exists (should be removed)"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Old bundle 0.21.2 removed"
fi

if yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.3")' catalog-template.yaml | grep -q "submariner.v0.21.3"; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ New bundle 0.21.3 added"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ New bundle 0.21.3 not found"
fi

NEW_SHA=$(yq eval '.entries[] | select(.schema == "olm.bundle" and .name == "submariner.v0.21.3") | .image' catalog-template.yaml | grep -oP 'sha256:\K[a-f0-9]{64}')

if [ "$NEW_SHA" = "1112223334445556667778889990000aaabbbcccdddeeefff000111222333444" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ New bundle has correct SHA"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ New bundle has incorrect SHA"
fi

OLD_CHANNEL_ENTRY=$(yq eval '.entries[] | select(.schema == "olm.channel" and .name == "stable-0.21") | .entries[] | select(.name == "submariner.v0.21.2")' catalog-template.yaml)

if [ -z "$OLD_CHANNEL_ENTRY" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Old bundle removed from channel"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Old bundle still in channel"
fi

NEW_CHANNEL_ENTRY=$(yq eval '.entries[] | select(.schema == "olm.channel" and .name == "stable-0.21") | .entries[] | select(.name == "submariner.v0.21.3")' catalog-template.yaml)

if [ -n "$NEW_CHANNEL_ENTRY" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ New bundle added to channel"

  SKIP_RANGE=$(echo "$NEW_CHANNEL_ENTRY" | yq eval '.skipRange' -)
  if [[ "$SKIP_RANGE" == *"<0.21.3"* ]] && [[ "$SKIP_RANGE" != *"0.21.2"* ]]; then
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ skipRange correctly skips 0.21.2: $SKIP_RANGE"
  else
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ skipRange incorrect: $SKIP_RANGE"
  fi

  REPLACES=$(echo "$NEW_CHANNEL_ENTRY" | yq eval '.replaces' -)
  if [ "$REPLACES" = "submariner.v0.21.0" ]; then
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ Replaces field correct: $REPLACES"
  else
    TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ Replaces field incorrect: $REPLACES (expected submariner.v0.21.0)"
  fi
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ New bundle not in channel"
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

if [ -f "catalog-4-20/bundles/bundle-v0.21.3.yaml" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ New bundle file exists in built catalog"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ New bundle file not found in built catalog"
fi

if [ ! -f "catalog-4-20/bundles/bundle-v0.21.2.yaml" ]; then
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Old bundle file removed from built catalog"
else
  TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1))
  echo "  ✗ Old bundle file still exists in built catalog"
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
  echo "FAILED: REPLACE workflow test"
  exit 1
fi

echo "[SUCCESS] REPLACE workflow test passed"
