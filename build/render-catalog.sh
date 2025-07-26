#! /bin/bash

set -e

git checkout catalog-template-*.yaml

if [[ $(basename "${PWD}") != "submariner-operator-product-fbc" ]]; then
  echo "error: Script must be run from the base of the repository."
  exit 1
fi

# Render the template to a catalog

##### Special case for OCP <=4.16 #####
echo "Rendering catalogs with olm.bundle.object for OCP <=4.16 ..."
old_catalog_templates=$(find catalog-template-*.yaml | grep -e "4-14" -e "4-15" -e "4-16")
for old_catalog_template in ${old_catalog_templates}; do
  echo "  Rendering catalog with ${old_catalog_template} ..."
  opm alpha render-template basic "${old_catalog_template}" -o=yaml >"${old_catalog_template//-template/}"
done
#######################################

echo ""

#catalog_templates=$(find catalog-template-*.yaml -not -name "catalog-template-4-14.yaml")
catalog_templates=$(find catalog-template-*.yaml | grep -v -e "4-14" -e "4-15" -e "4-16")

echo "Rendering catalogs with olm.csv.meatadata for OCP >=4.17 ..."
for catalog_template in ${catalog_templates}; do
  echo "  Rendering catalog with ${catalog_template} ..."
  opm alpha render-template basic "${catalog_template}" -o=yaml --migrate-level=bundle-object-to-csv-metadata >"${catalog_template//-template/}"
done

# Decompose the catalog into files for consumability
catalogs=$(find catalog-*.yaml -not -name "catalog-template*.yaml")
rm -rf catalog-*/

for catalog_file in ${catalogs}; do
  catalog_dir=${catalog_file%.yaml}
  echo "Decomposing ${catalog_file} into directory for consumability: ${catalog_dir}/ ..."
  mkdir -p "${catalog_dir}/bundles" "${catalog_dir}/channels"

  yq eval-all -0 'select(.schema == "olm.bundle")' ${catalog_file} | \
  while IFS= read -r -d 




rm catalog-template-*.yaml

# Use oldest catalog to populate bundle names for reference
oldest_catalog=$(find catalog-* -type d | head -1)

for bundle in "${oldest_catalog}"/bundles/*.yaml; do
  bundle_image=$(yq '.image' "${bundle}")
  bundle_name=$(yq '.name' "${bundle}")

  yq '.entries[] |= select(.image == "'"${bundle_image}"'").name = "'"${bundle_name}"'"' -i catalog-template.yaml
done

# Sort catalog
yq '.entries |= (sort_by(.schema, .name) | reverse)' -i catalog-template.yaml
yq '.entries |=
    [(.[] | select(.schema == "olm.package"))] +
   ([(.[] | select(.schema == "olm.channel"))] | sort_by(.name)) +
   ([(.[] | select(.schema == "olm.bundle"))] | sort_by(.name))' -i catalog-template.yaml

# Fix sed issues on mac by using GSED
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
SED="sed"
if [ "${OS}" == "darwin" ]; then
  SED="gsed"
fi

# Replace the Konflux images with production images
for file in catalog-template.yaml catalog-*/bundles/*.yaml; do
  ${SED} -i -E 's%quay.io/redhat-user-workloads/[^@]+%registry.redhat.io/rhacm2/submariner-operator-bundle%g' "${file}"
done
\0' bundle; do
    version=$(echo "${bundle}" | yq e '.properties[] | select(.type == "olm.package").value.version' -)
    echo "${bundle}" > "${catalog_dir}/bundles/bundle-v${version}.yaml"
  done

  yq eval-all -0 'select(.schema == "olm.channel")' ${catalog_file} | \
  while IFS= read -r -d 




rm catalog-template-*.yaml

# Use oldest catalog to populate bundle names for reference
oldest_catalog=$(find catalog-* -type d | head -1)

for bundle in "${oldest_catalog}"/bundles/*.yaml; do
  bundle_image=$(yq '.image' "${bundle}")
  bundle_name=$(yq '.name' "${bundle}")

  yq '.entries[] |= select(.image == "'"${bundle_image}"'").name = "'"${bundle_name}"'"' -i catalog-template.yaml
done

# Sort catalog
yq '.entries |= (sort_by(.schema, .name) | reverse)' -i catalog-template.yaml
yq '.entries |=
    [(.[] | select(.schema == "olm.package"))] +
   ([(.[] | select(.schema == "olm.channel"))] | sort_by(.name)) +
   ([(.[] | select(.schema == "olm.bundle"))] | sort_by(.name))' -i catalog-template.yaml

# Fix sed issues on mac by using GSED
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
SED="sed"
if [ "${OS}" == "darwin" ]; then
  SED="gsed"
fi

# Replace the Konflux images with production images
for file in catalog-template.yaml catalog-*/bundles/*.yaml; do
  ${SED} -i -E 's%quay.io/redhat-user-workloads/[^@]+%registry.redhat.io/rhacm2/submariner-operator-bundle%g' "${file}"
done
\0' channel; do
    name=$(echo "${channel}" | yq e '.name' -)
    echo "${channel}" > "${catalog_dir}/channels/channel-${name}.yaml"
  done

  yq eval 'select(.schema == "olm.package")' ${catalog_file} > "${catalog_dir}/package.yaml"

  rm "${catalog_file}"
done





rm catalog-template-*.yaml

# Use oldest catalog to populate bundle names for reference
oldest_catalog=$(find catalog-* -type d | head -1)

for bundle in "${oldest_catalog}"/bundles/*.yaml; do
  bundle_image=$(yq '.image' "${bundle}")
  bundle_name=$(yq '.name' "${bundle}")

  yq '.entries[] |= select(.image == "'"${bundle_image}"'").name = "'"${bundle_name}"'"' -i catalog-template.yaml
done

# Sort catalog
yq '.entries |= (sort_by(.schema, .name) | reverse)' -i catalog-template.yaml
yq '.entries |=
    [(.[] | select(.schema == "olm.package"))] +
   ([(.[] | select(.schema == "olm.channel"))] | sort_by(.name)) +
   ([(.[] | select(.schema == "olm.bundle"))] | sort_by(.name))' -i catalog-template.yaml

# Fix sed issues on mac by using GSED
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
SED="sed"
if [ "${OS}" == "darwin" ]; then
  SED="gsed"
fi

# Replace the Konflux images with production images
for file in catalog-template.yaml catalog-*/bundles/*.yaml; do
  ${SED} -i -E 's%quay.io/redhat-user-workloads/[^@]+%registry.redhat.io/rhacm2/submariner-operator-bundle%g' "${file}"
done
