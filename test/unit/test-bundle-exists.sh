#!/bin/bash
#
# test-bundle-exists.sh - Unit tests for bundle query functions
#
# Tests bundle_exists_in_template, get_bundle_entry, and get_bundle_image functions.
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

#------------------------------------------------------------------------------
# Setup
#------------------------------------------------------------------------------

setup_fixture() {
  cp "${REPO_ROOT_DIR}/test/fixtures/fixture-0-21.yaml" catalog-template.yaml
}

cleanup_fixture() {
  rm -f catalog-template.yaml
}

#------------------------------------------------------------------------------
# Test Cases - bundle_exists_in_template
#------------------------------------------------------------------------------

test_bundle_exists_true() {
  setup_fixture
  bundle_exists_in_template "submariner.v0.21.2"
  assert_exit_code 0 "Bundle v0.21.2 exists"
  cleanup_fixture
}

test_bundle_exists_false() {
  setup_fixture
  set +e
  bundle_exists_in_template "submariner.v0.99.0"
  local exit_code=$?
  set -e
  cleanup_fixture
  [ $exit_code -eq 1 ]
  assert_exit_code 0 "Bundle v0.99.0 does not exist"
}

test_bundle_exists_empty_name() {
  setup_fixture
  set +e
  bundle_exists_in_template ""
  local exit_code=$?
  set -e
  cleanup_fixture
  [ $exit_code -eq 1 ]
  assert_exit_code 0 "Empty bundle name returns error"
}

test_bundle_exists_no_file() {
  rm -f catalog-template.yaml
  set +e
  bundle_exists_in_template "submariner.v0.21.0"
  local exit_code=$?
  set -e
  [ $exit_code -eq 1 ]
  assert_exit_code 0 "Missing catalog-template.yaml returns error"
}

#------------------------------------------------------------------------------
# Test Cases - get_bundle_entry
#------------------------------------------------------------------------------

test_get_bundle_entry_exists() {
  setup_fixture
  local entry
  entry=$(get_bundle_entry "submariner.v0.21.0")
  cleanup_fixture

  # Verify entry is not empty
  if [ -z "$entry" ]; then
    TESTS_RUN=$((TESTS_RUN + 1))
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ get_bundle_entry returns non-empty for existing bundle"
    return 1
  fi

  TESTS_RUN=$((TESTS_RUN + 1))
  TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ get_bundle_entry returns non-empty for existing bundle"
}

test_get_bundle_entry_not_exists() {
  setup_fixture
  local entry
  entry=$(get_bundle_entry "submariner.v0.99.0")
  cleanup_fixture
  assert_equals "" "$entry" "get_bundle_entry returns empty for non-existent bundle"
}

#------------------------------------------------------------------------------
# Test Cases - get_bundle_image
#------------------------------------------------------------------------------

test_get_bundle_image_exists() {
  setup_fixture
  local image
  image=$(get_bundle_image "submariner.v0.21.0")
  cleanup_fixture

  # Verify image contains expected SHA
  if [[ "$image" != *"sha256:7a23eb13e0197b4eab7a645ff18c1abd63a39234c55c0e19b8c1c39aa2fe6e99"* ]]; then
    TESTS_RUN=$((TESTS_RUN + 1))
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ get_bundle_image returns correct image URL"
    echo "    Expected SHA: 7a23eb13e0197b4eab7a645ff18c1abd63a39234c55c0e19b8c1c39aa2fe6e99"
    echo "    Actual image: $image"
    return 1
  fi

  TESTS_RUN=$((TESTS_RUN + 1))
  TESTS_PASSED=$((TESTS_PASSED + 1))
  echo "  ✓ get_bundle_image returns correct image URL"
}

test_get_bundle_image_not_exists() {
  setup_fixture
  local image
  image=$(get_bundle_image "submariner.v0.99.0")
  cleanup_fixture
  assert_equals "" "$image" "get_bundle_image returns empty for non-existent bundle"
}

test_get_bundle_image_empty_name() {
  setup_fixture
  set +e
  get_bundle_image "" 2>/dev/null
  local exit_code=$?
  set -e
  cleanup_fixture
  [ $exit_code -eq 1 ]
  assert_exit_code 0 "get_bundle_image returns error for empty name"
}

#------------------------------------------------------------------------------
# Run Tests
#------------------------------------------------------------------------------

run_tests "test_bundle_*"
