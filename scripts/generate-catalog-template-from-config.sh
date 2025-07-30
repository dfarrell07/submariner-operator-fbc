#!/bin/bash

set -e

INPUT_FILE="submariner-catalog-config-4.19.yaml"
OUTPUT_FILE="catalog-template-default.yaml"

echo "Generating template from ${INPUT_FILE} to ${OUTPUT_FILE}..."

# Copy the input file to the output file
cp "${INPUT_FILE}" "${OUTPUT_FILE}"

sed -i 's/defaultChannel: stable-0.20/defaultChannel: DEFAULT_CHANNEL_VAR/g' "${OUTPUT_FILE}"




echo "Template generation complete."
