#!/bin/bash
#
# test-audit-bundle-urls.sh - Unit tests for audit_bundle_urls function
#
# Tests bundle URL auditing logic including:
# - Detection of quay.io bundles in catalog
# - Release status checking via skopeo
# - Categorization into CONVERTIBLE vs UNRELEASED arrays
# - Timeout and error handling
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

# Extract and source the audit_bundle_urls function from update-bundle.sh
# This avoids executing main() at the end of the script
awk '/^audit_bundle_urls\(\) \{/,/^}$/ {print}' "${REPO_ROOT_DIR}/scripts/update-bundle.sh" > /tmp/audit-func-$$.sh
source /tmp/audit-func-$$.sh
rm -f /tmp/audit-func-$$.sh

# Initialize global arrays that the function expects
UNRELEASED_BUNDLES=()
CONVERTIBLE_BUNDLES=()

#------------------------------------------------------------------------------
# Test Setup Helpers
#------------------------------------------------------------------------------

setup_test_catalog() {
  local catalog_content="$1"
  echo "$catalog_content" > catalog-template.yaml
}

cleanup_test_catalog() {
  rm -f catalog-template.yaml
}

# Mock skopeo to return specific exit codes
mock_skopeo() {
  local exit_code="$1"
  cat > "${MOCK_BIN_DIR}/skopeo" <<EOF
#!/bin/bash
exit $exit_code
EOF
  chmod +x "${MOCK_BIN_DIR}/skopeo"
}

# Mock timeout wrapper
setup_timeout_mock() {
  cat > "${MOCK_BIN_DIR}/timeout" <<'EOF'
#!/bin/bash
shift  # Remove timeout value
exec "$@"
EOF
  chmod +x "${MOCK_BIN_DIR}/timeout"
}

#------------------------------------------------------------------------------
# Test Cases
#------------------------------------------------------------------------------

test_no_quay_bundles() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.21.0
    image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle'

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "0" "${#CONVERTIBLE_BUNDLES[@]}" "No convertible bundles when all use registry.redhat.io"
  assert_equals "0" "${#UNRELEASED_BUNDLES[@]}" "No unreleased bundles when all use registry.redhat.io"

  cleanup_test_catalog
}

test_single_released_bundle() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle'

  mock_skopeo 0  # Exit 0 = bundle exists at registry.redhat.io

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "1" "${#CONVERTIBLE_BUNDLES[@]}" "One convertible bundle found"
  assert_equals "0" "${#UNRELEASED_BUNDLES[@]}" "No unreleased bundles"
  assert_equals "submariner.v0.22.1" "${CONVERTIBLE_BUNDLES[0]}" "Correct bundle name in CONVERTIBLE array"

  cleanup_test_catalog
}

test_single_unreleased_bundle() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.23.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-23@sha256:def456abc1234567def456abc1234567def456abc1234567def456abc1234567
    schema: olm.bundle'

  mock_skopeo 1  # Exit 1 = bundle not found at registry.redhat.io

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "0" "${#CONVERTIBLE_BUNDLES[@]}" "No convertible bundles"
  assert_equals "1" "${#UNRELEASED_BUNDLES[@]}" "One unreleased bundle found"
  assert_equals "submariner.v0.23.1" "${UNRELEASED_BUNDLES[0]}" "Correct bundle name in UNRELEASED array"

  cleanup_test_catalog
}

test_timeout_handling() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.22.0
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:timeout01234567890timeout01234567890timeout01234567890timeout0123456
    schema: olm.bundle'

  mock_skopeo 124  # Exit 124 = timeout

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "0" "${#CONVERTIBLE_BUNDLES[@]}" "Timeout bundles not added to CONVERTIBLE"
  assert_equals "0" "${#UNRELEASED_BUNDLES[@]}" "Timeout bundles not added to UNRELEASED (indeterminate state)"

  cleanup_test_catalog
}

test_mixed_bundle_status() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.21.0
    image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:e533406d832461cd8889f5e95569ea9f8dbbd57b51dcd08b56050ba1e3775ad0
    schema: olm.bundle
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle
  - name: submariner.v0.23.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-23@sha256:def456abc1234567def456abc1234567def456abc1234567def456abc1234567
    schema: olm.bundle'

  # Create a smart mock that returns different exit codes based on SHA
  cat > "${MOCK_BIN_DIR}/skopeo" <<'EOF'
#!/bin/bash
# Exit 0 for abc123 SHA (v0.22.1), 1 for def456 SHA (v0.23.1)
if echo "$@" | grep -q "abc123def45678"; then
  exit 0
else
  exit 1
fi
EOF
  chmod +x "${MOCK_BIN_DIR}/skopeo"

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "1" "${#CONVERTIBLE_BUNDLES[@]}" "One convertible bundle (v0.22.1)"
  assert_equals "1" "${#UNRELEASED_BUNDLES[@]}" "One unreleased bundle (v0.23.1)"
  assert_equals "submariner.v0.22.1" "${CONVERTIBLE_BUNDLES[0]}" "v0.22.1 is convertible"
  assert_equals "submariner.v0.23.1" "${UNRELEASED_BUNDLES[0]}" "v0.23.1 is unreleased"

  cleanup_test_catalog
}

test_multiple_released_bundles() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.21.2
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:def456abc1234567def456abc1234567def456abc1234567def456abc1234567
    schema: olm.bundle'

  mock_skopeo 0  # All bundles released

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  audit_bundle_urls >/dev/null 2>&1

  assert_equals "2" "${#CONVERTIBLE_BUNDLES[@]}" "Two convertible bundles found"
  assert_equals "0" "${#UNRELEASED_BUNDLES[@]}" "No unreleased bundles"

  cleanup_test_catalog
}

test_bundle_without_sha() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.22.0
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22:latest
    schema: olm.bundle'

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  # Should handle gracefully with warning
  audit_bundle_urls >/dev/null 2>&1

  assert_equals "0" "${#CONVERTIBLE_BUNDLES[@]}" "Tag-based URLs skipped (no SHA to check)"
  assert_equals "0" "${#UNRELEASED_BUNDLES[@]}" "Tag-based URLs not categorized"

  cleanup_test_catalog
}

test_missing_catalog_file() {
  rm -f catalog-template.yaml

  CONVERTIBLE_BUNDLES=()
  UNRELEASED_BUNDLES=()

  # Should exit with error - run in subshell to capture exit code without exiting test
  local exit_code=0
  (audit_bundle_urls >/dev/null 2>&1) || exit_code=$?

  assert_exit_code 1 "$exit_code" "Exits with error when catalog-template.yaml missing"
}

#------------------------------------------------------------------------------
# Test Execution
#------------------------------------------------------------------------------

# Setup mock environment
MOCK_BIN_DIR="/tmp/submariner-fbc-test-bin-$$"
mkdir -p "$MOCK_BIN_DIR"
export PATH="$MOCK_BIN_DIR:$PATH"

setup_timeout_mock

# Run all tests
run_tests "test_"

# Cleanup
rm -rf "$MOCK_BIN_DIR"

# Print summary
print_test_summary

exit $((TESTS_FAILED > 0 ? 1 : 0))
