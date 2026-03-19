#!/bin/bash
#
# integration-mocks.sh - Shared mock functions for integration tests
#
# Provides mock implementations of external commands (oc, skopeo, timeout, make)
# for integration testing workflows without external dependencies.
#

# Global mock state
MOCK_BIN_DIR=""

#------------------------------------------------------------------------------
# Mock Setup
#------------------------------------------------------------------------------

# Setup mock oc command for snapshot queries
# Parameters: $1 = snapshot name, $2 = bundle SHA, $3 = bundle image (optional)
setup_mock_oc() {
  local snapshot_name="$1"
  local bundle_sha="$2"
  local bundle_image="${3:-quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle}"

  oc() {
    case "$1" in
      get)
        if [[ "$2" == "snapshots" ]]; then
          echo "$snapshot_name	push"
        elif [[ "$2" == "snapshot" ]]; then
          cat <<EOF
{
  "apiVersion": "appstudio.redhat.com/v1alpha1",
  "kind": "Snapshot",
  "metadata": {
    "name": "$snapshot_name",
    "namespace": "submariner-tenant"
  },
  "spec": {
    "components": [
      {
        "name": "submariner-bundle",
        "containerImage": "${bundle_image}@sha256:${bundle_sha}"
      }
    ]
  }
}
EOF
        fi
        ;;
    esac
  }
  export -f oc
}

# Setup mock binaries directory
setup_mock_bin_dir() {
  MOCK_BIN_DIR="/tmp/submariner-fbc-test-bin-$$"
  mkdir -p "$MOCK_BIN_DIR"

  # Mock skopeo - accept any registry
  cat > "$MOCK_BIN_DIR/skopeo" <<'EOF'
#!/bin/bash
exit 0
EOF
  chmod +x "$MOCK_BIN_DIR/skopeo"

  # Mock timeout - passthrough
  cat > "$MOCK_BIN_DIR/timeout" <<'EOF'
#!/bin/bash
shift
exec "$@"
EOF
  chmod +x "$MOCK_BIN_DIR/timeout"

  export PATH="$MOCK_BIN_DIR:$PATH"
}

# Setup mock make command for catalog operations
# Parameters: $1 = version, $2 = bundle SHA
setup_mock_make() {
  local version="$1"
  local bundle_sha="$2"

  make() {
    case "$1" in
      build-catalogs)
        for v in 14 15 16 17 18 19 20 21; do
          mkdir -p "catalog-4-$v/bundles" "catalog-4-$v/channels"
          cat > "catalog-4-$v/bundles/bundle-v${version}.yaml" <<EOF
---
image: quay.io/test/bundle@sha256:${bundle_sha}
name: submariner.v${version}
schema: olm.bundle
EOF
        done
        ;;
      validate-catalogs) ;;
      opm)
        mkdir -p bin
        touch bin/opm
        chmod +x bin/opm
        ;;
      *) command make "$@" ;;
    esac
  }
  export -f make
}

#------------------------------------------------------------------------------
# Mock Cleanup
#------------------------------------------------------------------------------

cleanup_integration_mocks() {
  [ -n "${MOCK_BIN_DIR:-}" ] && rm -rf "$MOCK_BIN_DIR"
  unset MOCK_BIN_DIR
}
