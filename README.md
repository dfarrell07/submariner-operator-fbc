# Submariner Operator FBC

Automates File-Based Catalog (FBC) deployment and lifecycle management for the Submariner operator across multiple OpenShift versions using GitOps.

**What is FBC?** Declarative YAML format for distributing Kubernetes operators via OLM with GitOps and multi-version support.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Which Workflow Do I Need?](#which-workflow-do-i-need)
- [Makefile Targets](#makefile-targets)
- [Troubleshooting](#troubleshooting)
- [Glossary](#glossary)

## Prerequisites

**Authentication:**

- **Konflux cluster access** (for snapshot queries):

  ```bash
  oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/
  ```
- **Registry authentication**: `podman login registry.redhat.io` (requires Red Hat subscription)
- **GitHub CLI**: `gh auth login`
- **Git**: Ensure `git config user.name` and `git config user.email` are set

**Required Tools:**

- **Core:** `oc`, `gh`, `git`, `make`, `podman`, `skopeo`, `bash`, `realpath`, `go` (for platform detection), `opm` v1.56.0 (auto-installed via `make opm`)
- **Text processing:** `curl`, `jq`, `yq`, `grep`, `awk`, `sed`
- **System utilities:** `csplit`, `timeout`, `find`, `cat`, `tar`, `sort` (with --version-sort), `tr`, `mktemp`, `mkdir`, `chmod`
- **Linting (CI only):** `yamllint` (install via `pip install yamllint`), `shellcheck`, `npm` (provides markdownlint)

**Environment Notes:**

- **⚠️ VPN:** Disconnect from Red Hat corporate VPN before running `make build-catalogs`, `make update-bundle`, or `podman login registry.redhat.io` (VPN blocks registry.redhat.io for security)
- **Supported OCP Versions:** 4.14 through 4.21 (see `drop-versions.json` for OCP-to-Submariner minimum version mappings)

**Verify prerequisites:**

```bash
# Authentication
oc whoami --show-server && gh auth status && git config user.name
podman login --get-login registry.redhat.io 2>/dev/null || echo "Run: podman login registry.redhat.io"

# Tools
for tool in gh yq skopeo jq go; do command -v $tool >/dev/null || echo "WARNING: $tool not found"; done
./bin/opm version >/dev/null 2>&1 || echo "Run: make opm"
```

## Quick Start

**Setup:** Verify release completed, cd to repo root, create branch: `git checkout -b 0.22.1-stage`

**Scenarios** (auto-detected): UPDATE (rebuild existing), ADD (new version), REPLACE (skip broken version).

```bash
# UPDATE: Rebuild existing version with new SHA (most common)
make update-bundle VERSION=0.22.1

# ADD: Add new version to catalog
make update-bundle VERSION=0.22.2

# REPLACE: Skip broken version (VERSION=new, REPLACE=broken)
make update-bundle VERSION=0.22.3 REPLACE=0.22.2

# SNAPSHOT: Use explicit snapshot instead of auto-detection
make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894
```

**Next steps:** Review (`git show`), push, create PR (`gh pr create --title "..." --body "..."`), wait for CI (~5-15 min), merge.

**Post-merge verification:** See [update-catalog.md](.agents/workflows/update-catalog.md) section 5 for snapshot verification (~15-30 min).

## Which Workflow Do I Need?

- **Add/update bundles** (most common): [update-catalog.md](.agents/workflows/update-catalog.md)
- **Add new OCP version**: [add-ocp-version.md](.agents/workflows/add-ocp-version.md)

*Note: [update-prod-url.md](.agents/workflows/update-prod-url.md) is deprecated (automatic URL conversion now handled by `update-bundle`).*

## Makefile Targets

### Workflows

| Target | Description | Usage |
| --- | --- | --- |
| `update-bundle` | Add/update bundles with scenario detection | `make update-bundle VERSION=<version> [SNAPSHOT=...] [REPLACE=...]` |
| `build-catalogs` | Build catalogs for all OCP versions | `make build-catalogs` |
| `validate-catalogs` | Validate catalog structure with opm | `make validate-catalogs` |
| `fetch-catalog` | Extract production catalog | `make fetch-catalog [OCP_VERSION=<version>] [PACKAGE=<package>]` |

**Flags:** `SKIP_BUILD_CATALOGS=true` (skip catalog rebuild), `SKIP_AUTH_TESTS=true` (skip auth tests).

### Testing & Quality

| Target | Description | Usage |
| --- | --- | --- |
| `test` | Unit + integration tests (~90s) | `make test` |
| `test-e2e` | End-to-end tests (~45s, requires cluster) | `make test-e2e` |
| `shellcheck` | Lint shell scripts | `make shellcheck` |
| `mdlint` | Lint Markdown | `make mdlint` |
| `yamllint` | Lint YAML | `make yamllint` |
| `lint` | Run all linting | `make lint` |
| `ci` | Validation + linting + tests (no e2e) | `make ci` |

### Images & Tools

| Target | Description | Usage |
| --- | --- | --- |
| `build-image` | Build OCI catalog image | `make build-image` |
| `run-image` | Build and run on port 50051 | `make run-image` |
| `test-image` | Build, run, and test image | `make test-image` |
| `stop-image` | Stop running image | `make stop-image` |
| `extract-image` | Extract image filesystem | `make extract-image IMAGE=<image> [OUTPUT_DIR=<path>]` |
| `opm` | Install opm v1.56.0 | `make opm` |
| `grpcurl` | Install grpcurl v1.9.3 | `make grpcurl` |
| `clean` | Clean artifacts and restore from git | `make clean` |

## Repository Structure

```text
submariner-operator-fbc/
├── catalog-template.yaml       # Source template (edit this)
├── catalog-4-14/ ... 4-21/     # Generated catalogs (auto-built, do not edit)
├── drop-versions.json          # OCP-to-Submariner version mappings
├── catalog.Dockerfile
├── Makefile
├── CLAUDE.md
├── DCO
├── LICENSE
├── OWNERS
├── .gitignore
├── .yamllint
├── .markdownlint.yml
├── bin/                        # opm v1.56.0, grpcurl v1.9.3
├── scripts/
│   ├── update-bundle.sh        # Main workflow script
│   ├── render-catalog.sh
│   ├── format-yaml.sh
│   ├── fetch-catalog-containerized.sh
│   ├── generate-catalog-template.sh
│   ├── image-extract.sh
│   ├── reset-test-environment.sh
│   └── lib/
├── build/
│   └── build.sh
├── .agents/workflows/
├── .github/workflows/
├── .tekton/                    # Konflux pipelines (4-16 through 4-21)
│   └── images-mirror-set.yaml  # 4KB limit
└── test/
    ├── unit/
    ├── integration/
    ├── e2e/
    ├── lib/
    └── test.sh
```

## Catalog Generation

`make build-catalogs` filters `catalog-template.yaml` per OCP version (via `drop-versions.json`), renders with `opm alpha render-template`, converts bundle URLs from quay.io to registry.redhat.io, and formats YAML. Validate with `make validate-catalogs`.

## Production Catalog Extraction

Compare local changes against deployed catalogs:

```bash
make fetch-catalog OCP_VERSION=4.21 PACKAGE=submariner
```

## Troubleshooting

### Common Errors

#### VPN Connection Issues

```text
Error: Failed to access registry.redhat.io
Error: x509: certificate signed by unknown authority
```

**Solution:** Disconnect from Red Hat VPN before accessing registry.redhat.io.

#### Snapshot Issues

```text
✗ ERROR: No push-event snapshot found for version X-Y
✗ ERROR: Snapshot <snapshot-name> not found
✗ ERROR: Bundle component <component-name> not found in snapshot
✗ ERROR: Snapshot has no test status (may still be building)
```

**Solutions:** Wait for Konflux build; check status with `oc get snapshot $SNAPSHOT -n submariner-tenant -o yaml`; specify snapshot: `make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894`.

#### Test Failures (Local Development)

```text
ERROR: Required tool not found: oc
ERROR: Cannot access registry.redhat.io via skopeo
```

**Solution:** Install missing tools; use `SKIP_AUTH_TESTS=true make test` to skip auth tests.

#### REPLACE Scenario Errors

```text
✗ ERROR: Cannot replace - version X.Y.Z not found in catalog
✗ ERROR: Cannot replace - version X.Y.Z already exists in catalog
```

**Solution:** `REPLACE=` specifies existing broken bundle; `VERSION=` specifies new bundle. Check `catalog-template.yaml`.

### Mirror File Size Limit (4096 bytes)

Only one unreleased Y-stream allowed due to `.tekton/images-mirror-set.yaml` size limit (4096 bytes). `make update-bundle` automatically converts released bundles to registry.redhat.io and removes unreleased bundles from other Y-streams:

```text
ℹ️  Removing unreleased bundle from Y-stream 0-21: submariner.v0.21.0
```

## Glossary

### Version Notation

- `0.X.Y`: Bundle names (e.g., `submariner.v0.22.1`)
- `0-X-SUFFIX`: Snapshot names (e.g., `submariner-0-22-r6894`)
- `0-X` (Y-stream): Minor version series covering all patch releases (e.g., `submariner-bundle-0-22`)

### Core Concepts

- **Bundle**: Versioned operator package
- **scenario**: Workflow mode - UPDATE (rebuild existing), ADD (new version), or REPLACE (skip broken version)
- **Mirror/Mirroring**: Image replication from quay.io to cluster registries

### Abbreviations

- **FBC**: File-Based Catalog
- **OCP**: OpenShift Container Platform
- **PR**: Pull Request
- **SHA**: Secure Hash Algorithm digest
- **CI/CD**: Continuous Integration/Deployment
- **VPN**: Virtual Private Network
- **YAML**: Human-readable data serialization format

### Tools

- **opm**: Operator Package Manager
- **skopeo**: Container image inspection tool
- **podman**: Container engine
- **Tekton**: Kubernetes-native CI/CD framework

### Konflux & Registry

- **Konflux**: Red Hat's CI/CD platform
- **Snapshot**: Konflux build output
- **quay.io**: Pre-release registry
- **registry.redhat.io**: Production registry
