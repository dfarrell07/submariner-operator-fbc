# Submariner Operator FBC

Manages File-Based Catalogs (FBC) for the Submariner operator across OpenShift Container Platform (OCP) versions 4.14 through 4.21 using GitOps workflows.

**What is FBC?** A modern declarative YAML format for distributing Kubernetes operators via OLM (Operator Lifecycle Manager). FBCs define operator bundles (versioned packages), channels (upgrade paths), and metadata as files. This enables GitOps workflows and multi-version support, unlike legacy index images.

## Table of Contents

**Getting Started:**

- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Which Workflow Do I Need?](#which-workflow-do-i-need)

**Reference:**

- [Makefile Targets](#makefile-targets)

**Understanding the Repository:**

- [Repository Structure](#repository-structure)
- [Catalog Generation](#catalog-generation)
- [Extracting Production Catalogs](#extracting-production-catalogs)
- [Testing](#testing)

**Help:**

- [Troubleshooting](#troubleshooting)
- [Glossary](#glossary)

## Prerequisites

**Environment:**
- Konflux cluster access:
  ```bash
  oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/
  ```
- Disconnect from Red Hat VPN before catalog operations (registry.redhat.io blocks corporate VPN connections)
- Registry authentication:
  ```bash
  podman login registry.redhat.io
  ```

**Required Tools:**
- Core: `oc`, `gh`, `git`, `make`, `podman`, `skopeo`
- Text processing: `curl`, `jq`, `yq`, `grep`, `awk`, `sed`
- System utilities: `csplit`, `timeout`, `find`, `cat`, `tar`, `sort` (with --version-sort)

See [workflow docs](.agents/workflows/) for detailed requirements per scenario.

## Quick Start

Add or update Submariner operator bundles:

```bash
# UPDATE: Rebuild existing version with new SHA (most common)
make update-bundle VERSION=0.21.2

# ADD: Add new version to catalog
make update-bundle VERSION=0.23.0

# REPLACE: Skip broken version
make update-bundle VERSION=0.21.2 REPLACE=0.21.1
```

**What this does:** Detects your scenario (UPDATE if version exists, ADD if new, REPLACE if skipping broken version), updates the catalog template, converts released bundles to production URLs, rebuilds catalogs for all supported OCP versions, validates with opm, and creates a signed-off commit.

**After running:** Review with `git show`, then push and create a PR (validation already completed by script).

See [update-catalog.md](.agents/workflows/update-catalog.md) for detailed workflow documentation.

## Which Workflow Do I Need?

**Common tasks:**

- **Adding or updating Submariner bundles** (most common): [update-catalog.md](.agents/workflows/update-catalog.md)
- **Adding support for new OCP version**: [add-ocp-version.md](.agents/workflows/add-ocp-version.md)

> **Note:** The manual URL sync workflow ([update-prod-url.md](.agents/workflows/update-prod-url.md)) is deprecated. The `update-bundle` script handles this automatically.

## Makefile Targets

### Main Workflow

| Target | Description | Usage |
| --- | --- | --- |
| `update-bundle` | Add/update operator bundles with scenario detection | `make update-bundle VERSION=<version> [SNAPSHOT=<name>] [REPLACE=<version>]` |

### Catalog Operations

| Target | Description | Usage |
| --- | --- | --- |
| `build-catalogs` | Build catalogs for all OCP versions (4-14 through 4-21) | `make build-catalogs` |
| `validate-catalogs` | Validate catalog structure | `make validate-catalogs` |
| `fetch-catalog` | Extract production catalog (defaults: OCP_VERSION=4.21, PACKAGE=submariner) | `OCP_VERSION=<version> PACKAGE=<name> make fetch-catalog` |
| `extract-image` | Extract container image filesystem | `make extract-image IMAGE=<image> [OUTPUT_DIR=<path>]` |

### Container Image Operations

| Target | Description | Usage |
| --- | --- | --- |
| `build-image` | Build OCI catalog image | `make build-image` |
| `run-image` | Build and run catalog image on port 50051 | `make run-image` |
| `test-image` | Test catalog image | `make test-image` |
| `stop-image` | Stop catalog image | `make stop-image` |

### Testing

| Target | Description | Usage |
| --- | --- | --- |
| `test` | Run unit + integration tests (~90s) | `make test` |
| `test-e2e` | Run end-to-end tests (~45s, requires cluster) | `make test-e2e` |

### Linting

| Target | Description | Usage |
| --- | --- | --- |
| `shellcheck` | Lint shell scripts | `make shellcheck` |
| `mdlint` | Lint Markdown files | `make mdlint` |
| `yamllint` | Lint YAML files | `make yamllint` |
| `lint` | Run all linting | `make lint` |
| `ci` | Run catalog validation, linting, and fast tests | `make ci` |

### Tool Installation

| Target | Description | Usage |
| --- | --- | --- |
| `opm` | Install `opm` (Operator Package Manager) v1.56.0 | `make opm` |
| `grpcurl` | Install `grpcurl` v1.9.3 | `make grpcurl` |

### Utilities

| Target | Description | Usage |
| --- | --- | --- |
| `clean` | Clean build/test artifacts and restore from git | `make clean` |

## Repository Structure

```text
submariner-operator-fbc/
├── catalog-template.yaml       # Source template (edit this)
├── catalog-4-14/ ... 4-21/     # Generated (do not edit)
├── drop-versions.json          # OCP version filtering config
├── catalog.Dockerfile          # OCI catalog image build
├── Makefile                    # Build automation
├── .gitignore                  # Git ignore patterns
├── .yamllint                   # YAML linting config
├── .markdownlint.yml           # Markdown linting config
├── bin/                        # Downloaded tools (opm on-demand)
├── scripts/                    # Bundle automation and rendering
│   └── lib/                    # Shared functions
├── build/
│   └── build.sh                # Catalog generation orchestrator
├── .agents/workflows/          # Workflow documentation
├── .github/workflows/          # CI automation (lint, test, validate)
├── .tekton/                    # Konflux pipelines (per-OCP-version)
│   └── images-mirror-set.yaml  # Image mirroring configuration
└── test/                       # Unit, integration, e2e tests
    └── lib/                    # Shared test infrastructure
```

## Catalog Generation

The `make build-catalogs` command:

1. **Filters** `catalog-template.yaml` by OCP version using `drop-versions.json`
   - Excludes bundles with versions older than the configured minimum Y-stream
   - Creates intermediate `catalog-template-4-*.yaml` files
   - Example: OCP 4.19 with minimum "0.19" excludes versions <0.19 (like 0.18.x) and includes 0.19.x and higher
2. **Renders** templates with `opm alpha render-template` and splits into individual files
   - OCP ≤ 4.16: Uses standard rendering
   - OCP ≥ 4.17: Adds metadata migration flag for newer OCP compatibility
   - Uses authenticated local opm for private registries and podman for public registries
   - Splits output into `catalog-*/bundles/`, `catalog-*/channels/`, `catalog-*/package.yaml`
3. **Sorts** `catalog-template.yaml` entries (package first, then channels and bundles alphabetically)
4. **Converts** bundle URLs in generated catalogs from quay.io to registry.redhat.io
5. **Formats** YAML files
6. **Cleans up** intermediate template files

Validate with `make validate-catalogs`.

## Extracting Production Catalogs

Extract production catalogs from Red Hat's operator index:

```bash
make fetch-catalog OCP_VERSION=4.19 PACKAGE=submariner
```

Output: `submariner-catalog-config-4.19.yaml`

## Testing

Run `make test` for unit and integration tests, or `make test-e2e` for end-to-end validation (requires cluster access).

> **Tip:** Skip cluster-dependent tests with `SKIP_AUTH_TESTS=true make test`

## Troubleshooting

### Common Errors

#### VPN Connection Issues

```text
Error: Failed to access registry.redhat.io
Error: x509: certificate signed by unknown authority
```

See [Prerequisites](#prerequisites). Ensure you're disconnected from Red Hat VPN.

#### Authentication Failures

```text
Error: No push-event snapshot found
Error: Unauthorized: authentication required
```

Verify authentication (see [Prerequisites](#prerequisites) for setup):
- Check cluster access: `oc whoami --show-console`
- If expired, re-authenticate to Konflux and registry.redhat.io

#### Bundle Version Mismatch

```text
Error: opm validate fails
Error: Bundle submariner.vX.Y.Z not found in channel
```

- Verify VERSION argument format in make commands: `0.22.1` (not `v0.22.1`)
- Check bundle exists in snapshot: `oc get snapshot $SNAPSHOT -n submariner-tenant -o yaml`
- Rebuild catalogs: `make build-catalogs validate-catalogs`

#### Test Failures (Local Development)

```text
Error: skopeo inspect failed
Error: oc command not found
```

Skip authentication-required tests: `SKIP_AUTH_TESTS=true make test`

#### Catalog Build Errors

```text
Error: SHA mismatch between template and catalogs
Error: Catalog-4-XX validation failed
```

- Verify no manual edits to `catalog-4-*/` directories
- Re-run build process: `make build-catalogs`
- Check template syntax: `yq eval catalog-template.yaml`

### Known Constraints

#### Mirror File Size Limit (4096 bytes)

The Tekton task result constraint limits `.tekton/images-mirror-set.yaml` to 4096 bytes, restricting catalogs to one unreleased Y-stream at a time.

**Why the constraint matters:** Unreleased bundles use temporary quay.io workspace URLs that require mirror entries for cluster access. Each Y-stream requires ~9 mirror entries (bundle + 8 component images). Released bundles use registry.redhat.io URLs and don't need mirrors.

**Automatic enforcement:** `make update-bundle` enforces this by:

- Converting released bundles to registry.redhat.io (removes their mirror entries)
- Removing unreleased bundles from other Y-streams when adding/updating

```text
ℹ️  Removing unreleased bundle from Y-stream 0-23: submariner.v0.23.0
```

No action required - this is expected behavior.

## Glossary

**Core Concepts:**

- **OLM**: Manages operator installation, upgrades, and lifecycle operations
- **Bundle**: Versioned operator package with manifests and metadata
- **Channel**: Upgrade path for bundles (e.g., `stable-0.22`)
- **skipRange**: OLM metadata allowing direct upgrades (e.g., bundle `submariner.v0.21.2` with skipRange `>=0.20.0 <0.21.2` lets users skip patch versions 0.21.0 and 0.21.1)

**Version Notation:**

- `0.X.Y` (semver): Bundle names (e.g., `submariner.v0.22.1`)
- `0-X-SUFFIX` (dashed): Snapshot names with 5-character alphanumeric suffix (e.g., `submariner-0-22-r6894`) or full timestamp (e.g., `submariner-0-22-20260326-225632-000`)
- `0-X` (Y-stream): Minor version identifier (the Y in X.Y.Z semver) used in component names (e.g., `submariner-bundle-0-22` for all 0.22.x releases)

**Additional Terms:**

- **FBC**: File-Based Catalog (YAML format for operator distribution)
- **OCP**: OpenShift Container Platform

**Konflux & Registry:**

- **Konflux**: Red Hat's internal CI/CD platform for building and testing operators (requires Red Hat employee access)
- **Snapshot**: Konflux build output containing bundle image
- **quay.io**: Temporary workspace registry (pre-release bundles)
- **registry.redhat.io**: Production registry (released bundles)
