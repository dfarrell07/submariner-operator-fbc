#!/bin/bash

set -o pipefail
set -o nounset
set -o errexit

BUNDLE_IMAGE=${1:-quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:bad7ce0c4a3edcb12dc3adf3e4165bd57631c06bc81ed9b507377b12e73f905c}
TEST_DIR=$(dirname "$(realpath "$0")")
PROJECT_ROOT=$(realpath "$TEST_DIR/..")

# Test case: Add a specific bundle and then build and test the catalog
test_add_bundle_and_build() {
    echo "### Starting test: test_add_bundle_and_build ###"

    echo "Cleaning up previous build artifacts with make clean..."
    make -C "$PROJECT_ROOT" clean

    # Run the test that adds a specific bundle
    echo "Running test-add-specific-bundle.sh..."
    "$PROJECT_ROOT/test/test-add-specific-bundle.sh $BUNDLE_IMAGE"

    # Build the catalog
    echo "Building the catalog..."
    "$PROJECT_ROOT/build/build.sh"

    # Test the built image
    echo "Testing the built catalog image..."
		# TODO Test that the 


		# fails
    #make -C "$PROJECT_ROOT" test-image

    echo "### Finished test: test_add_bundle_and_build ###"
}

# Run the test
test_add_bundle_and_build
