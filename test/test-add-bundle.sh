#!/bin/bash

set -euo pipefail

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

# Source the assert_output function
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/test_lib.sh"

./scripts/reset-test-environment.sh

REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/..")

# Run from the repo root
cd "${REPO_ROOT_DIR}"

TEST_CATALOG_TEMPLATE="catalog-template.yaml"
ORIGINAL_CATALOG_TEMPLATE="original_catalog_template.yaml"

# Setup: Create a dummy catalog-template.yaml
cat <<EOF > "${TEST_CATALOG_TEMPLATE}"
---
schema: olm.template.basic
entries:
  - defaultChannel: stable
    icon:
      base64data: somebase64data
      mediatype: image/svg+xml
    name: submariner
    schema: olm.package
  - name: alpha-0.21
    package: submariner
    schema: olm.channel
    entries:
      - name: submariner.v0.20.0
        skipRange: '>=0.4.0 <0.20.0'
EOF

cp "${TEST_CATALOG_TEMPLATE}" "${ORIGINAL_CATALOG_TEMPLATE}"

# Test data
TEST_BUNDLE_IMAGE="quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:bad7ce0c4a3edcb12dc3adf3e4165bd57631c06bc81ed9b507377b12e73f905c"
TEST_BUNDLE_VERSION="v0.21.0-rc0"
TEST_BUNDLE_NAME="submariner.${TEST_BUNDLE_VERSION}"
TEST_CHANNEL="alpha-0.21"

# --- Test Case 1: Default behavior (no replaces, no skip_range) ---
echo "--- Running Test Case 1: Default behavior ---"
cp "${ORIGINAL_CATALOG_TEMPLATE}" "${TEST_CATALOG_TEMPLATE}"
./build/add-bundle.sh "${TEST_BUNDLE_IMAGE}"

# Verification
assert_output "${TEST_BUNDLE_NAME}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].name' "${TEST_CATALOG_TEMPLATE}")" "Unexpected bundle name"
assert_output "submariner.v0.20.0" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].replaces' "${TEST_CATALOG_TEMPLATE}")" "Unexpected replaces value"
assert_output ">=0.20.0 <0.21.0-rc0" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].skipRange' "${TEST_CATALOG_TEMPLATE}")" "Unexpected skipRange value"
echo "--- Test Case 1 Passed ---"


# --- Test Case 2: With 'replaces' argument ---
echo "--- Running Test Case 2: With 'replaces' argument ---"
cp "${ORIGINAL_CATALOG_TEMPLATE}" "${TEST_CATALOG_TEMPLATE}"
TEST_REPLACES="submariner.v0.19.0"
./build/add-bundle.sh "${TEST_BUNDLE_IMAGE}" "${TEST_REPLACES}"

# Verification
assert_output "${TEST_BUNDLE_NAME}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].name' "${TEST_CATALOG_TEMPLATE}")" "Unexpected bundle name"
assert_output "${TEST_REPLACES}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].replaces' "${TEST_CATALOG_TEMPLATE}")" "Unexpected replaces value"
assert_output ">=0.19.0 <0.21.0-rc0" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].skipRange' "${TEST_CATALOG_TEMPLATE}")" "Unexpected skipRange value"
echo "--- Test Case 2 Passed ---"


# --- Test Case 3: With 'skip_range' argument ---
echo "--- Running Test Case 3: With 'skip_range' argument ---"
cp "${ORIGINAL_CATALOG_TEMPLATE}" "${TEST_CATALOG_TEMPLATE}"
TEST_SKIP_RANGE=">0.20.0"
# The script expects replaces as arg 2, so pass an empty string
./build/add-bundle.sh "${TEST_BUNDLE_IMAGE}" "" "${TEST_SKIP_RANGE}"

# Verification
assert_output "${TEST_BUNDLE_NAME}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].name' "${TEST_CATALOG_TEMPLATE}")" "Unexpected bundle name"
assert_output "submariner.v0.20.0" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].replaces' "${TEST_CATALOG_TEMPLATE}")" "Unexpected replaces value"
assert_output "${TEST_SKIP_RANGE}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].skipRange' "${TEST_CATALOG_TEMPLATE}")" "Unexpected skipRange value"
echo "--- Test Case 3 Passed ---"


# --- Test Case 4: With both 'replaces' and 'skip_range' ---
echo "--- Running Test Case 4: With both 'replaces' and 'skip_range' ---"
cp "${ORIGINAL_CATALOG_TEMPLATE}" "${TEST_CATALOG_TEMPLATE}"
TEST_REPLACES="submariner.v0.19.0"
TEST_SKIP_RANGE=">0.19.0"
./build/add-bundle.sh "${TEST_BUNDLE_IMAGE}" "${TEST_REPLACES}" "${TEST_SKIP_RANGE}"

# Verification
assert_output "${TEST_BUNDLE_NAME}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].name' "${TEST_CATALOG_TEMPLATE}")" "Unexpected bundle name"
assert_output "${TEST_REPLACES}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].replaces' "${TEST_CATALOG_TEMPLATE}")" "Unexpected replaces value"
assert_output "${TEST_SKIP_RANGE}" "$(yq '.entries[] | select(.schema == "olm.channel" and .name == "'"${TEST_CHANNEL}"'") | .entries[-1].skipRange' "${TEST_CATALOG_TEMPLATE}")" "Unexpected skipRange value"
echo "--- Test Case 4 Passed ---"

# Cleanup
rm "${TEST_CATALOG_TEMPLATE}"
rm "${ORIGINAL_CATALOG_TEMPLATE}"

echo "All test cases passed for add-bundle.sh"
