#!/bin/bash

set -e

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
REPO_ROOT_DIR=$(realpath "${SCRIPT_DIR}/..")

# Run from the repo root
cd "${REPO_ROOT_DIR}"

HISTORICAL_RELEASES_FILE="${REPO_ROOT_DIR}/historical-releases.yaml"

if [ ! -f "${HISTORICAL_RELEASES_FILE}" ]; then
    echo "Error: historical-releases.yaml not found!" >&2
    exit 1
fi

# Read the releases from the yaml file and process them
yq -r '.releases[] | .image + " " + .note' "${HISTORICAL_RELEASES_FILE}" | while read -r image note; do
    echo "Processing bundle: ${image} (${note})"
    "${REPO_ROOT_DIR}/test/test-add-specific-bundle.sh" "${image}" "${note}"
    echo "--------------------------------------------------"
done

echo "All historical releases processed."
