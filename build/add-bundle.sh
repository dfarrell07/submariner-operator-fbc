#! /bin/bash

set -e

if [[ $(basename "${PWD}") != "submariner-operator-fbc" ]]; then
  echo "error: Script must be run from the base of the repository."
  exit 1
fi

bundle_image=${1}
replaces=${2}
skip_range_lower=${3}
skip_range_upper=${4}

if [[ -z "${bundle_image}" ]]; then
  echo "error: the bundle image to be added must be provided as a positional argument."
  exit 1
fi

# Parse bundle
bundle_json=$(skopeo inspect --override-os=linux --override-arch=amd64 "docker://${bundle_image}")
bundle_digest=$(echo "${bundle_json}" | jq -r ".Digest")
bundle_version=$(echo "${bundle_json}" | jq -r ".Labels.version")
bundle_channels=$(echo "${bundle_json}" | jq -r '.Labels["operators.operatorframework.io.bundle.channels.v1"]')

echo "* Found bundle: ${bundle_digest}"
echo "* Found version: ${bundle_version}"
echo "* Found channels: ${bundle_channels}"

if [[ -n $(yq '.entries[] | select(.image == "'"${bundle_image}"'")' catalog-template.yaml) ]]; then
  echo "error: bundle entry already exists."
  exit 1
fi

# Add bundle
bundle_entry="
  name: submariner.${bundle_version}
  image: ${bundle_image}
  schema: olm.bundle
" yq '.entries += env(bundle_entry)' -i catalog-template.yaml

# Add bundle to channels
for channel in ${bundle_channels//,/ }; do
  echo "  Adding to channel: ${channel}"
  if [[ -z $(yq '.entries[] | select(.schema == "olm.channel") | select(.name == "'"${channel}"'")' catalog-template.yaml) ]]; then
    #latest_channel=$(yq '.entries[] | select(.schema == "olm.channel").name' catalog-template.yaml | grep -v stable | sort --version-sort | tail -1)
    #new_channel=$(yq '.entries[] | select(.name == "'"${latest_channel}"'") | .name = "'"${channel}"'"' catalog-template.yaml)
    #echo "  Creating new ${channel} channel from ${latest_channel}"

    echo "  Creating new ${channel} channel ..."
    new_channel="
      name: ${channel}
      package: submariner
      schema: olm.channel
      entries: []
    "
    new_channel=${new_channel} yq '.entries += env(new_channel)' -i catalog-template.yaml
  fi

  # Determine the skipRange value before adding the entry
  if [[ -n "${skip_range_lower}" && -n "${skip_range_upper}" ]]; then
    skip_range_val=">=${skip_range_lower} <${skip_range_upper}"
  elif [[ $(yq e '.entries[] | select(.schema == "olm.channel") | select(.name == "'"${channel}"'").entries | length' catalog-template.yaml) -gt 0 ]]; then
    replaces_bundle_name=$(yq e '.entries[] | select(.schema == "olm.channel") | select(.name == "'"${channel}"'").entries[-1].name' catalog-template.yaml)
    replaces_version=$(echo "${replaces_bundle_name}" | sed 's/submariner.v//')
    skip_range_val=">=${replaces_version} <${bundle_version#v}"
  else
    # First entry in a new channel, use a default
    skip_range_val=">=0.16.0 <${bundle_version#v}"
  fi

  if [[ $(yq e '.entries[] | select(.schema == "olm.channel") | select(.name == "'"${channel}"'").entries | length' catalog-template.yaml) -gt 0 ]]; then
    if [[ -z "${replaces}" ]]; then
      replaces_bundle_name=$(yq e '.entries[] | select(.schema == "olm.channel") | select(.name == "'"${channel}"'").entries[-1].name' catalog-template.yaml)
    else
      replaces_bundle_name=${replaces}
    fi
    channel_entry="
      name: submariner.${bundle_version}
      replaces: ${replaces_bundle_name}
      skipRange: '${skip_range_val}'
    " yq '.entries[] |= select(.schema == "olm.channel") |= select(.name == "'"${channel}"'").entries += env(channel_entry)' -i catalog-template.yaml
  else
    # No previous version to replace
    echo "    adding first version to entries (no replaces version)"
    channel_entry="
      name: submariner.${bundle_version}
      skipRange: '${skip_range_val}'
    " yq '.entries[] |= select(.schema == "olm.channel") |= select(.name == "'"${channel}"'").entries += env(channel_entry)' -i catalog-template.yaml
  fi
done

./scripts/format-yaml.sh
