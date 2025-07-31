#!/bin/bash

set -e

rm -f original_catalog_template_add_build.yaml test_catalog_template_add_build.yaml
rm -rf catalog-4-14 catalog-4-15 catalog-4-16 catalog-4-17 catalog-4-18 catalog-4-19
git restore catalog-4-14 catalog-4-15 catalog-4-16 catalog-4-17 catalog-4-18 catalog-4-19
git restore catalog-template.yaml

./scripts/cleanup-generated-files.sh
