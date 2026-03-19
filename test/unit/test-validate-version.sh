#!/bin/bash
#
# test-validate-version.sh - Unit tests for validate_version_format function
#
# Tests version validation logic for Submariner versions (0.X.Y >= 0.18.0).
#

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/../..")

# Source functions under test
source "${REPO_ROOT_DIR}/scripts/lib/catalog-functions.sh"
source "${REPO_ROOT_DIR}/scripts/lib/test-helpers.sh"

#------------------------------------------------------------------------------
# Test Cases - Valid Versions
#------------------------------------------------------------------------------

test_validate_version_minimum() {
  validate_version_format "0.18.0" 2>/dev/null
  assert_exit_code 0 "Minimum supported version 0.18.0"
}

test_validate_version_valid_0_21_2() {
  validate_version_format "0.21.2" 2>/dev/null
  assert_exit_code 0 "Valid version 0.21.2"
}

test_validate_version_valid_0_99_99() {
  validate_version_format "0.99.99" 2>/dev/null
  assert_exit_code 0 "Valid version 0.99.99"
}

test_validate_version_valid_single_digit_patch() {
  validate_version_format "0.22.0" 2>/dev/null
  assert_exit_code 0 "Valid version with single-digit patch (0.22.0)"
}

#------------------------------------------------------------------------------
# Test Cases - Too Old (< 0.18.0)
#------------------------------------------------------------------------------

test_validate_version_too_old_0_17_6() {
  validate_version_format "0.17.6" 2>/dev/null
  assert_exit_code 1 "Reject version 0.17.6 (< 0.18.0)"
}

test_validate_version_too_old_0_10_0() {
  validate_version_format "0.10.0" 2>/dev/null
  assert_exit_code 1 "Reject version 0.10.0 (< 0.18.0)"
}

test_validate_version_too_old_0_0_1() {
  validate_version_format "0.0.1" 2>/dev/null
  assert_exit_code 1 "Reject version 0.0.1 (< 0.18.0)"
}

#------------------------------------------------------------------------------
# Test Cases - Invalid Format
#------------------------------------------------------------------------------

test_validate_version_invalid_major_version() {
  validate_version_format "1.0.0" 2>/dev/null
  assert_exit_code 1 "Reject major version != 0 (1.0.0)"
}

test_validate_version_invalid_missing_patch() {
  validate_version_format "0.21" 2>/dev/null
  assert_exit_code 1 "Reject version without patch (0.21)"
}

test_validate_version_invalid_missing_minor() {
  validate_version_format "0" 2>/dev/null
  assert_exit_code 1 "Reject version without minor (0)"
}

test_validate_version_invalid_extra_components() {
  validate_version_format "0.21.2.1" 2>/dev/null
  assert_exit_code 1 "Reject version with extra components (0.21.2.1)"
}

test_validate_version_invalid_with_v_prefix() {
  validate_version_format "v0.21.2" 2>/dev/null
  assert_exit_code 1 "Reject version with 'v' prefix (v0.21.2)"
}

test_validate_version_invalid_dashed_format() {
  validate_version_format "0-21-2" 2>/dev/null
  assert_exit_code 1 "Reject dashed format (0-21-2)"
}

test_validate_version_empty_string() {
  validate_version_format "" 2>/dev/null
  assert_exit_code 1 "Reject empty string"
}

test_validate_version_non_numeric_minor() {
  validate_version_format "0.abc.0" 2>/dev/null
  assert_exit_code 1 "Reject non-numeric minor (0.abc.0)"
}

test_validate_version_non_numeric_patch() {
  validate_version_format "0.21.xyz" 2>/dev/null
  assert_exit_code 1 "Reject non-numeric patch (0.21.xyz)"
}

#------------------------------------------------------------------------------
# Run Tests
#------------------------------------------------------------------------------

run_tests "test_validate_version_*"
