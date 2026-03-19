#!/bin/bash
#
# test-extract-sha.sh - Unit tests for extract_sha function
#
# Tests SHA256 extraction from container image URLs with various formats.
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

#------------------------------------------------------------------------------
# Test Cases
#------------------------------------------------------------------------------

test_extract_sha_valid_quay() {
  local url="quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:7a23eb13e0197b4eab7a645ff18c1abd63a39234c55c0e19b8c1c39aa2fe6e99"
  local result
  result=$(extract_sha "$url")
  assert_equals "7a23eb13e0197b4eab7a645ff18c1abd63a39234c55c0e19b8c1c39aa2fe6e99" "$result" "Extract SHA from quay.io URL"
}

test_extract_sha_valid_registry_redhat() {
  local url="registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:abc123def4567890123456789012345678901234567890123456789012345678"
  local result
  result=$(extract_sha "$url")
  assert_equals "abc123def4567890123456789012345678901234567890123456789012345678" "$result" "Extract SHA from registry.redhat.io URL"
}

test_extract_sha_no_sha_tag_based() {
  local url="quay.io/repo/image:latest"
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Return empty for tag-based URL"
}

test_extract_sha_no_sha_version_tag() {
  local url="quay.io/repo/image:v1.0.0"
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Return empty for version tag URL"
}

test_extract_sha_invalid_sha_too_short() {
  local url="quay.io/repo/image@sha256:short"
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Reject SHA with invalid length (too short)"
}

test_extract_sha_invalid_sha_non_hex() {
  local url="quay.io/repo/image@sha256:zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Reject SHA with non-hex characters"
}

test_extract_sha_empty_string() {
  local url=""
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Return empty for empty input"
}

test_extract_sha_sha384_not_supported() {
  local url="quay.io/repo/image@sha384:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  local result
  result=$(extract_sha "$url")
  assert_equals "" "$result" "Return empty for SHA384 (only SHA256 supported)"
}

#------------------------------------------------------------------------------
# Run Tests
#------------------------------------------------------------------------------

run_tests "test_extract_sha_*"
