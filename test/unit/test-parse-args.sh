#!/bin/bash
#
# test-parse-args.sh - Unit tests for version format validation and parsing
#
# Tests version string normalization and Y-stream extraction logic.
# Note: Full parse_args() testing requires integration tests due to global state.
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

#------------------------------------------------------------------------------
# Helper function to test version normalization and Y-stream extraction
#------------------------------------------------------------------------------

# Extract Y-stream from version (X.Y.Z → X.Y)
extract_ystream() {
  local version="$1"
  echo "${version%.*}"
}

# Convert Y-stream to dashed format (X.Y → X-Y)
ystream_to_dash() {
  local ystream="$1"
  echo "${ystream//./-}"
}

# Normalize version (strip leading 'v')
normalize_version() {
  local version="$1"
  echo "${version#v}"
}

#------------------------------------------------------------------------------
# Test Cases - Version Normalization
#------------------------------------------------------------------------------

test_normalize_version_with_v_prefix() {
  local result
  result=$(normalize_version "v0.21.2")
  assert_equals "0.21.2" "$result" "Strip 'v' prefix from v0.21.2"
}

test_normalize_version_without_v_prefix() {
  local result
  result=$(normalize_version "0.21.2")
  assert_equals "0.21.2" "$result" "No change for version without 'v' prefix"
}

test_normalize_version_empty_string() {
  local result
  result=$(normalize_version "")
  assert_equals "" "$result" "Empty string remains empty"
}

#------------------------------------------------------------------------------
# Test Cases - Y-stream Extraction
#------------------------------------------------------------------------------

test_extract_ystream_0_21_2() {
  local result
  result=$(extract_ystream "0.21.2")
  assert_equals "0.21" "$result" "Extract Y-stream from 0.21.2"
}

test_extract_ystream_0_18_0() {
  local result
  result=$(extract_ystream "0.18.0")
  assert_equals "0.18" "$result" "Extract Y-stream from 0.18.0"
}

test_extract_ystream_0_99_99() {
  local result
  result=$(extract_ystream "0.99.99")
  assert_equals "0.99" "$result" "Extract Y-stream from 0.99.99"
}

#------------------------------------------------------------------------------
# Test Cases - Y-stream Dash Conversion
#------------------------------------------------------------------------------

test_ystream_to_dash_0_21() {
  local result
  result=$(ystream_to_dash "0.21")
  assert_equals "0-21" "$result" "Convert 0.21 to dashed format"
}

test_ystream_to_dash_0_18() {
  local result
  result=$(ystream_to_dash "0.18")
  assert_equals "0-18" "$result" "Convert 0.18 to dashed format"
}

test_ystream_to_dash_0_99() {
  local result
  result=$(ystream_to_dash "0.99")
  assert_equals "0-99" "$result" "Convert 0.99 to dashed format"
}

#------------------------------------------------------------------------------
# Test Cases - Combined Version Processing
#------------------------------------------------------------------------------

test_version_processing_pipeline() {
  local version="v0.21.2"

  # Step 1: Normalize
  version=$(normalize_version "$version")
  assert_equals "0.21.2" "$version" "Step 1: Normalize v0.21.2 → 0.21.2"

  # Step 2: Validate
  validate_version_format "$version" 2>/dev/null
  assert_exit_code 0 "Step 2: Validate 0.21.2"

  # Step 3: Extract Y-stream
  local ystream
  ystream=$(extract_ystream "$version")
  assert_equals "0.21" "$ystream" "Step 3: Extract Y-stream 0.21.2 → 0.21"

  # Step 4: Convert to dash
  local ystream_dash
  ystream_dash=$(ystream_to_dash "$ystream")
  assert_equals "0-21" "$ystream_dash" "Step 4: Convert to dash 0.21 → 0-21"
}

test_version_processing_invalid_version() {
  local version="v1.0.0"

  # Step 1: Normalize
  version=$(normalize_version "$version")
  assert_equals "1.0.0" "$version" "Normalize v1.0.0 → 1.0.0"

  # Step 2: Validate (should fail)
  validate_version_format "$version" 2>/dev/null
  assert_exit_code 1 "Validation fails for invalid major version"
}

#------------------------------------------------------------------------------
# Run Tests
#------------------------------------------------------------------------------

run_tests "test_*"
