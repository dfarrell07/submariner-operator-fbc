#!/bin/bash
set -euo pipefail

if [[ "${SKIP_AUTH_TESTS:-false}" = "true" ]]; then
  echo "Skipping test-add-historical-bundles.sh as SKIP_AUTH_TESTS is set to true."
  exit 0
fi

./scripts/reset-test-environment.sh

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/..")

# Run from the repo root
cd "${REPO_ROOT_DIR}"

# Read the historical bundle images from the YAML file
for i in $(yq e '.historical_bundle_images | keys | .[]' "${REPO_ROOT_DIR}/test/historical-bundle-images.yaml"); do
  IMAGE=$(yq e ".historical_bundle_images[${i}].image" "${REPO_ROOT_DIR}/test/historical-bundle-images.yaml")
  SKIP_RANGE_LOWER=$(yq e ".historical_bundle_images[${i}].skipRange" "${REPO_ROOT_DIR}/test/historical-bundle-images.yaml" | cut -d ' ' -f 1)
  SKIP_RANGE_UPPER=$(yq e ".historical_bundle_images[${i}].skipRange" "${REPO_ROOT_DIR}/test/historical-bundle-images.yaml" | cut -d ' ' -f 2)
  echo "--> Adding bundle: ${IMAGE} with skipRange: ${SKIP_RANGE_LOWER} ${SKIP_RANGE_UPPER}"
  make add-bundle BUNDLE_IMAGE="${IMAGE}" SKIP_RANGE_LOWER="${SKIP_RANGE_LOWER}" SKIP_RANGE_UPPER="${SKIP_RANGE_UPPER}"
  echo "--> Building catalogs after adding bundle: ${IMAGE}"
  make build-catalogs
  echo "--> Validating catalog after adding bundle: ${IMAGE}"
  make validate-catalog
done

echo "--> All historical bundles added."
