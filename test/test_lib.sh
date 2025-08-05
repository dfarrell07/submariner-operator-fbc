#!/bin/bash

assert_output() {
  expected="$1"
  actual="$2"
  message="$3"

  if [[ "${actual}" != "${expected}" ]]; then
    echo "Assertion failed: ${message}"
    echo "  Expected: ${expected}"
    echo "  Actual:   ${actual}"
    exit 1
  fi
}
