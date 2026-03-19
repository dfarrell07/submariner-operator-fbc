#!/bin/bash
#
# test-helpers.sh - Test assertion helpers for bash unit tests
#
# Provides assertion functions for bash test scripts following the
# existing test patterns in this repository.
#

# Global test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

#------------------------------------------------------------------------------
# Basic Assertions
#------------------------------------------------------------------------------

# Assert two strings are equal
# Parameters: $1 = expected, $2 = actual, $3 = optional description
assert_equals() {
  local expected="$1"
  local actual="$2"
  local description="${3:-}"

  TESTS_RUN=$((TESTS_RUN + 1))

  if [ "$expected" = "$actual" ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ ${description:-Assertion passed}"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ ${description:-Assertion failed}"
    echo "    Expected: '$expected'"
    echo "    Actual:   '$actual'"
    return 1
  fi
}

# Assert exit code matches expected
# Supports two calling patterns:
#   2-param: assert_exit_code EXPECTED_CODE "description" - uses $? from previous command
#   3-param: assert_exit_code EXPECTED_CODE ACTUAL_CODE "description" - uses explicit exit code
assert_exit_code() {
  local expected_code="$1"
  local prev_exit_code=$?  # Capture immediately before any other commands
  local actual_code
  local description

  # Detect calling pattern: if $2 is numeric AND $3 exists, use 3-param form
  if [[ "${2:-}" =~ ^[0-9]+$ ]] && [ -n "${3:-}" ]; then
    actual_code="$2"
    description="$3"
  else
    actual_code=$prev_exit_code
    description="${2:-}"
  fi

  TESTS_RUN=$((TESTS_RUN + 1))

  if [ "$expected_code" -eq "$actual_code" ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ ${description:-Exit code $expected_code}"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ ${description:-Exit code mismatch}"
    echo "    Expected: $expected_code"
    echo "    Actual:   $actual_code"
    return 1
  fi
}

# Assert command fails (returns non-zero)
# Parameters: $1 = command to run, $2 = optional description
# Note: Runs command with set +e to prevent script exit
assert_fails() {
  local description="${1:-}"

  TESTS_RUN=$((TESTS_RUN + 1))

  # Get the actual exit code from the command (already run, captured in $?)
  local actual_code=$?

  if [ "$actual_code" -ne 0 ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ ${description:-Command fails as expected}"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ ${description:-Command should have failed but succeeded}"
    return 1
  fi
}

#------------------------------------------------------------------------------
# File Assertions
#------------------------------------------------------------------------------

# Assert file exists
# Parameters: $1 = file path, $2 = optional description
assert_file_exists() {
  local file_path="$1"
  local description="${2:-File exists: $file_path}"

  TESTS_RUN=$((TESTS_RUN + 1))

  if [ -f "$file_path" ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ $description"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ $description"
    echo "    File not found: $file_path"
    return 1
  fi
}

# Assert file contains string
# Parameters: $1 = file path, $2 = search string, $3 = optional description
assert_file_contains() {
  local file_path="$1"
  local search_string="$2"
  local description="${3:-File contains: $search_string}"

  TESTS_RUN=$((TESTS_RUN + 1))

  if [ ! -f "$file_path" ]; then
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ $description"
    echo "    File not found: $file_path"
    return 1
  fi

  if grep -qF "$search_string" "$file_path"; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ $description"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ $description"
    echo "    String not found in $file_path: '$search_string'"
    return 1
  fi
}

#------------------------------------------------------------------------------
# JSON Assertions
#------------------------------------------------------------------------------

# Assert JSON field matches expected value
# Parameters: $1 = JSON string, $2 = jq path, $3 = expected value, $4 = optional description
assert_json_field() {
  local json="$1"
  local path="$2"
  local expected="$3"
  local description="${4:-JSON field $path = $expected}"

  TESTS_RUN=$((TESTS_RUN + 1))

  local actual
  actual=$(echo "$json" | jq -r "$path" 2>/dev/null)
  local jq_status=$?

  if [ $jq_status -ne 0 ]; then
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ $description"
    echo "    jq parse error for path: $path"
    return 1
  fi

  if [ "$expected" = "$actual" ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✓ $description"
    return 0
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ✗ $description"
    echo "    Expected: '$expected'"
    echo "    Actual:   '$actual'"
    return 1
  fi
}

#------------------------------------------------------------------------------
# Test Execution
#------------------------------------------------------------------------------

# Run all test functions matching a pattern
# Parameters: $1 = test function name pattern (e.g., "test_*")
run_tests() {
  local pattern="$1"

  echo ""
  echo "Running tests matching: $pattern"
  echo "=================================="

  # Get all functions matching pattern using compgen
  local test_functions
  # Convert shell glob pattern to list of matching function names
  test_functions=$(compgen -A function | grep "^${pattern//\*/.*}" || true)

  if [ -z "$test_functions" ]; then
    echo "No test functions found matching: $pattern"
    exit 1
  fi

  # Run each test function
  local failed_tests=()
  for test_func in $test_functions; do
    echo ""
    echo "Running: $test_func"
    if ! "$test_func"; then
      failed_tests+=("$test_func")
    fi
  done

  # Print summary
  echo ""
  echo "=================================="
  echo "Test Summary:"
  echo "  Total:  $TESTS_RUN"
  echo "  Passed: $TESTS_PASSED"
  echo "  Failed: $TESTS_FAILED"

  if [ ${#failed_tests[@]} -gt 0 ]; then
    echo ""
    echo "Failed tests:"
    for test_func in "${failed_tests[@]}"; do
      echo "  - $test_func"
    done
    echo ""
    exit 1
  fi

  echo ""
  echo "[SUCCESS] All tests passed"
}
