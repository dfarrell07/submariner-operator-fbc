#!/bin/bash

set -e

echo "Running test for generate-catalog-template-from-config.sh..."

# Define paths
SCRIPT_PATH="scripts/generate-catalog-template-from-config.sh"
OUTPUT_FILE="catalog-template-default.yaml"
EXPECTED_STRING="defaultChannel: DEFAULT_CHANNEL_VAR"

# Clean up previous test run artifacts if any
rm -f "${OUTPUT_FILE}"

# Run the script
bash "${SCRIPT_PATH}"

# Check if the output file exists
if [ ! -f "${OUTPUT_FILE}" ]; then
    echo "Error: Output file ${OUTPUT_FILE} was not created."
    exit 1
fi

# Check if the expected string is present in the output file
if grep -q "${EXPECTED_STRING}" "${OUTPUT_FILE}"; then
    echo "Success: '${EXPECTED_STRING}' found in ${OUTPUT_FILE}."
    exit 0
else
    echo "Error: '${EXPECTED_STRING}' not found in ${OUTPUT_FILE}."
    cat "${OUTPUT_FILE}" # Print content for debugging
    exit 1
fi

# Clean up generated file
rm -f "${OUTPUT_FILE}"