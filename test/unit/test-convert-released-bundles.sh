#!/bin/bash
#
# test-convert-released-bundles.sh - Unit tests for convert_released_bundles function
#
# Tests bundle URL conversion logic including:
# - Single and multiple bundle conversion
# - SHA preservation during conversion
# - Error handling
# - Empty CONVERTIBLE_BUNDLES array handling
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

# Extract and source the convert_released_bundles and update_bundle_image functions
# This avoids executing main() at the end of the script
{
  awk '/^update_bundle_image\(\) \{/,/^}$/ {print}' "${REPO_ROOT_DIR}/scripts/update-bundle.sh"
  awk '/^convert_released_bundles\(\) \{/,/^}$/ {print}' "${REPO_ROOT_DIR}/scripts/update-bundle.sh"
} > /tmp/convert-func-$$.sh
source /tmp/convert-func-$$.sh
rm -f /tmp/convert-func-$$.sh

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

get_bundle_url() {
  local bundle_name="$1"
  BUNDLE_NAME="$bundle_name" yq eval '.entries[] | select(.schema == "olm.bundle" and .name == env(BUNDLE_NAME)) | .image' catalog-template.yaml
}

#------------------------------------------------------------------------------
# Test Cases
#------------------------------------------------------------------------------

test_no_convertible_bundles() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.21.0
    image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle'

  CONVERTIBLE_BUNDLES=()

  # Should return successfully without doing anything
  convert_released_bundles >/dev/null 2>&1
  local exit_code=$?

  assert_exit_code 0 "$exit_code" "Exits successfully when no bundles to convert"

  cleanup_test_catalog
}

test_single_bundle_conversion() {
  local original_sha="abc123def4567890abc123def4567890abc123def4567890abc123def4567890"
  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:${original_sha}
    schema: olm.bundle"

  CONVERTIBLE_BUNDLES=("submariner.v0.22.1")

  convert_released_bundles >/dev/null 2>&1
  local exit_code=$?

  assert_exit_code 0 "$exit_code" "Conversion succeeds"

  local new_url
  new_url=$(get_bundle_url "submariner.v0.22.1")

  assert_equals "registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${original_sha}" "$new_url" "URL converted to registry.redhat.io"

  # Verify SHA preserved
  local new_sha
  new_sha=$(extract_sha "$new_url")
  assert_equals "$original_sha" "$new_sha" "SHA preserved during conversion"

  cleanup_test_catalog
}

test_multiple_bundle_conversion() {
  local sha1="abc123def4567890abc123def4567890abc123def4567890abc123def4567890"
  local sha2="def456abc1234567def456abc1234567def456abc1234567def456abc1234567"

  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.21.2
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:${sha1}
    schema: olm.bundle
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:${sha2}
    schema: olm.bundle"

  CONVERTIBLE_BUNDLES=("submariner.v0.21.2" "submariner.v0.22.1")

  convert_released_bundles >/dev/null 2>&1
  local exit_code=$?

  assert_exit_code 0 "$exit_code" "Multiple bundle conversion succeeds"

  # Check first bundle
  local url1
  url1=$(get_bundle_url "submariner.v0.21.2")
  assert_equals "registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${sha1}" "$url1" "First bundle converted"

  # Check second bundle
  local url2
  url2=$(get_bundle_url "submariner.v0.22.1")
  assert_equals "registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${sha2}" "$url2" "Second bundle converted"

  cleanup_test_catalog
}

test_sha_preservation() {
  local test_sha="0a1743e8d528c04fb55daa6609dc6f14f17ac292a08bf17bfcb48f311f97e8a1"

  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:${test_sha}
    schema: olm.bundle"

  CONVERTIBLE_BUNDLES=("submariner.v0.22.1")

  convert_released_bundles >/dev/null 2>&1

  local converted_sha
  converted_sha=$(extract_sha "$(get_bundle_url 'submariner.v0.22.1')")

  assert_equals "$test_sha" "$converted_sha" "SHA exactly preserved (no truncation or modification)"

  cleanup_test_catalog
}

test_already_converted_bundle() {
  local sha="abc123def4567890abc123def4567890abc123def4567890abc123def4567890"

  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.21.0
    image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${sha}
    schema: olm.bundle"

  # Shouldn't happen in practice (audit_bundle_urls filters these), but test graceful handling
  CONVERTIBLE_BUNDLES=("submariner.v0.21.0")

  # Should attempt conversion (will be no-op since extracting SHA and rebuilding same URL)
  convert_released_bundles >/dev/null 2>&1
  local exit_code=$?

  assert_exit_code 0 "$exit_code" "Handles already-converted bundles gracefully"

  local url
  url=$(get_bundle_url "submariner.v0.21.0")
  assert_equals "registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${sha}" "$url" "URL unchanged"

  cleanup_test_catalog
}

test_mixed_conversion() {
  local sha1="released12345678released12345678released12345678released123456789012"
  local sha2="unrelea12345678unrelea12345678unrelea12345678unrelea123456789012"

  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:${sha1}
    schema: olm.bundle
  - name: submariner.v0.23.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-23@sha256:${sha2}
    schema: olm.bundle"

  # Only convert v0.22.1, leave v0.23.1 as quay.io
  CONVERTIBLE_BUNDLES=("submariner.v0.22.1")

  convert_released_bundles >/dev/null 2>&1

  local url1
  url1=$(get_bundle_url "submariner.v0.22.1")
  assert_equals "registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${sha1}" "$url1" "Released bundle converted"

  local url2
  url2=$(get_bundle_url "submariner.v0.23.1")
  assert_equals "quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-23@sha256:${sha2}" "$url2" "Unreleased bundle unchanged"

  cleanup_test_catalog
}

test_bundle_not_in_catalog() {
  setup_test_catalog 'schema: olm.template.basic
entries:
  - name: submariner.v0.21.0
    image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:abc123def4567890abc123def4567890abc123def4567890abc123def4567890
    schema: olm.bundle'

  # Try to convert a bundle that doesn't exist
  CONVERTIBLE_BUNDLES=("submariner.v0.99.9")

  # Should handle gracefully (get_bundle_image returns empty, extract_sha returns empty)
  convert_released_bundles >/dev/null 2>&1 || exit_code=$?

  # Conversion will fail because it can't find the bundle
  assert_exit_code 1 "$exit_code" "Fails when bundle not found in catalog"

  cleanup_test_catalog
}

test_conversion_output_format() {
  local sha="abc123def4567890abc123def4567890abc123def4567890abc123def4567890"

  setup_test_catalog "schema: olm.template.basic
entries:
  - name: submariner.v0.22.1
    image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:${sha}
    schema: olm.bundle"

  CONVERTIBLE_BUNDLES=("submariner.v0.22.1")

  local output
  output=$(convert_released_bundles 2>&1)

  # Check output contains conversion message
  echo "$output" | grep -q "Converting" || {
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ Output should contain 'Converting' message"
    return 1
  }
  TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ Output contains conversion progress messages"

  cleanup_test_catalog
}

#------------------------------------------------------------------------------
# Test Execution
#------------------------------------------------------------------------------

# Run all tests
run_tests "test_"

# Print summary
print_test_summary

exit $((TESTS_FAILED > 0 ? 1 : 0))
