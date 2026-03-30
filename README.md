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

- **Konflux**: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`
- **Registry**: `podman login registry.redhat.io` (requires Red Hat subscription)
- **GitHub**: `gh auth login`
- **Git**: Ensure `git config user.name` and `git config user.email` are set

**Required Tools:**

- **Core:** `oc`, `gh`, `git`, `make`, `podman`, `skopeo`, `bash`, `realpath`, `go` (for platform detection), `opm` v1.56.0 (auto-installed via `make opm`)
- **Text processing:** `curl`, `jq`, `yq`, `grep`, `awk`, `sed`
- **System utilities:** `csplit`, `timeout`, `find`, `cat`, `tar`, `sort` (with --version-sort), `tr`, `mktemp`, `mkdir`, `chmod`
- **Linting (CI only):** `yamllint` (install via `pip install yamllint`), `shellcheck`, `npm` (provides markdownlint)

**Environment Notes:**

- **⚠️ VPN:** Disconnect from Red Hat corporate VPN before running `make build-catalogs`, `make update-bundle`, or `podman login registry.redhat.io` (VPN blocks registry.redhat.io)
- **Supported OCP Versions:** 4.14 through 4.21 (see `drop-versions.json` for OCP-to-Submariner minimum version mappings)

**Verify prerequisites:**

```bash
oc whoami && gh auth status && git config user.name
for tool in yq skopeo jq go; do command -v $tool >/dev/null || echo "Missing: $tool"; done
./bin/opm version 2>&1 || echo "Run: make opm"
```

## Quick Start

**Setup:** Verify release completed, create branch: `git checkout -b 0.22.1-stage`

**Scenarios** (auto-detected): UPDATE (rebuild existing), ADD (new version), REPLACE (skip broken version).

```bash
# UPDATE: Rebuild with new SHA (most common)
make update-bundle VERSION=0.22.1

# ADD: Add new version
make update-bundle VERSION=0.22.2

# REPLACE: Skip broken version
make update-bundle VERSION=0.22.3 REPLACE=0.22.2

# SNAPSHOT: Explicit snapshot
make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894
```

**Next:** Review (`git show`), push, create PR, wait for CI (~5-15 min), merge.

**Post-merge verification:** See [update-catalog.md](.agents/workflows/update-catalog.md) section 5 for snapshot verification (~15-30 min).

## Which Workflow Do I Need?

**Add/update bundles** (most common): [update-catalog.md](.agents/workflows/update-catalog.md) • **Add new OCP version**: [add-ocp-version.md](.agents/workflows/add-ocp-version.md)

*Note: [update-prod-url.md](.agents/workflows/update-prod-url.md) is deprecated (automatic URL conversion handled by `update-bundle`).*

## Makefile Targets

### Workflows

| Target | Description | Usage |
| --- | --- | --- |
| `update-bundle` | Add/update bundles with scenario detection | `make update-bundle VERSION=<version> [SNAPSHOT=...] [REPLACE=...]` |
| `build-catalogs` | Build catalogs for all OCP versions | `make build-catalogs` |
| `validate-catalogs` | Validate catalog structure with opm | `make validate-catalogs` |
| `fetch-catalog` | Extract production catalog | `make fetch-catalog [OCP_VERSION=<version>] [PACKAGE=<package>]` |

### Testing & Quality

| Target | Description | Usage |
| --- | --- | --- |
| `test` | Unit + integration tests (~90s) | `make test` |
| `lint` | Lint shell, YAML, Markdown | `make lint` |
| `ci` | Validation + linting + tests | `make ci` |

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

## Key Files

- `catalog-template.yaml` - Source template (edit this)
- `catalog-4-14/` through `catalog-4-21/` - Generated catalogs (auto-built, do not edit)
- `drop-versions.json` - OCP-to-Submariner version mappings
- `scripts/update-bundle.sh` - Main workflow script
- `scripts/render-catalog.sh` - Catalog generation
- `.tekton/` - Konflux pipelines (4-16 through 4-21)
- `test/` - Unit, integration, and e2e tests

## Catalog Generation

`make build-catalogs` filters `catalog-template.yaml` per OCP version (via `drop-versions.json`), renders with `opm alpha render-template`, converts bundle URLs from quay.io to registry.redhat.io, and formats YAML. Validate with `make validate-catalogs`.

## Production Catalog Extraction

Compare local changes against deployed catalogs:

```bash
make fetch-catalog OCP_VERSION=4.21 PACKAGE=submariner
```

## Troubleshooting

**VPN Connection Issues:**

```text
Error: Failed to access registry.redhat.io
```

Disconnect from Red Hat VPN before accessing registry.redhat.io.

**Snapshot Issues:**

```text
✗ ERROR: No push-event snapshot found for version X-Y
✗ ERROR: Snapshot <snapshot-name> not found
```

Wait for Konflux build; check status: `oc get snapshot $SNAPSHOT -n submariner-tenant -o yaml`; or specify explicitly: `make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894`.

**REPLACE Scenario Errors:**

```text
✗ ERROR: Cannot replace - version X.Y.Z not found in catalog
```

`REPLACE=` specifies existing broken bundle; `VERSION=` specifies new bundle. Check `catalog-template.yaml`.

## Glossary

- `0.X.Y`: Bundle names (e.g., `submariner.v0.22.1`)
- `0-X-SUFFIX`: Snapshot names (e.g., `submariner-0-22-r6894`)
- `0-X` (Y-stream): Minor version series (e.g., `submariner-bundle-0-22`)
- **Bundle**: Versioned operator package
- **scenario**: UPDATE (rebuild), ADD (new version), or REPLACE (skip broken)
- **Mirror**: Image replication from quay.io to cluster registries
- **Snapshot**: Konflux build output
- **opm**: Operator Package Manager (v1.56.0)
