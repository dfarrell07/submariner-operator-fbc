# Submariner Operator FBC

This repository manages the File-Based Catalog (FBC) for the Submariner operator across multiple OpenShift Container Platform (OCP) versions.

**What is FBC?** File-Based Catalogs are the modern format for distributing Kubernetes operators via OLM
(Operator Lifecycle Manager). Unlike legacy index images, FBCs use declarative YAML files to define operator
bundles, channels, and upgrade paths, enabling GitOps workflows and easier multi-version support.

## Overview

This repository contains the templates, scripts, and configurations to
generate and manage the Submariner operator catalog for OCP versions 4.14
through 4.21. The catalog is maintained using automated workflows that handle
bundle updates, version management, and multi-version catalog generation.

## Repository Structure

```text
submariner-operator-fbc/
├── catalog-template.yaml       # Source template for all catalogs
├── catalog-4-14/ ... 4-21/     # Generated catalogs (8 OCP versions)
├── scripts/
│   ├── update-bundle.sh        # Main automation for bundle updates
│   ├── generate-catalog-template.sh
│   ├── render-catalog.sh
│   ├── format-yaml.sh
│   └── lib/
│       ├── catalog-functions.sh   # Pure functions for FBC manipulation
│       └── test-helpers.sh        # Test assertion helpers
├── build/
│   └── build.sh                # Orchestrates catalog generation
├── .agents/workflows/          # Detailed workflow documentation
└── test/
    ├── unit/                   # Unit tests (pure function testing)
    ├── integration/            # Integration tests (workflow scenarios)
    ├── fixtures/               # Test data (catalog templates, snapshots)
    └── test-*.sh               # Legacy integration tests
```

**Key files:**

- `catalog-template.yaml` - Single source of truth for all bundle definitions
- `catalog-4-*/ directories` - Generated FBC directories (DO NOT EDIT manually)
- `drop-versions.json` - Defines minimum Submariner version per OCP version

## Quick Start

**Update catalog with a new bundle:**

```bash
# Most common: Update existing version with new SHA (rebuild after Konflux build)
make update-bundle VERSION=0.23.1

# Add new Y-stream version (first release of 0.24.x)
make update-bundle VERSION=0.24.0

# Skip broken version (release 0.23.2 in place of problematic 0.23.1)
make update-bundle VERSION=0.23.2 REPLACE=0.23.1
```

**Prerequisites:**

- `oc` CLI logged into Konflux cluster (for snapshot detection)
- Disconnect from RH VPN (blocks registry.redhat.io access)
- Run from repository root directory
- Submariner bundle already released in submariner-release-management

See [Catalog Management](#catalog-management) for detailed workflows and
[`.agents/workflows/update-catalog.md`](.agents/workflows/update-catalog.md)
for complete documentation.

## Catalog Generation

The `make build-catalogs` command builds File-Based Catalogs for all 8 supported OCP versions (4.14-4.21). It uses
`build/build.sh` to orchestrate the build process:

**High-level process:**

1. Clean previous artifacts and generate version-specific templates
2. Render and decompose catalogs for each OCP version
3. Replace development URLs with production URLs
4. Format and validate all YAML files

**Detailed steps:**

1. **Clean Previous Artifacts:** Before starting the build, any existing `catalog-*` directories from previous runs are removed to
   ensure a clean build environment.
2. **Generate Version-Specific Templates:** The `scripts/generate-catalog-template.sh` script takes the main `catalog-template.yaml`
   as a base. For each supported OCP version defined in `drop-versions.json` (where keys are OCP versions and values are the minimum
   supported Submariner versions), it creates a version-specific template (e.g., `catalog-template-4-19.yaml`). It then prunes
   (removes) older bundles and channels from each of these templates according to the versions specified in `drop-versions.json`. This
   pruning also includes removing the `replaces` field from channels that end up with only one bundle.
3. **Render and Decompose Catalogs:** The `scripts/render-catalog.sh` script processes each of the version-specific templates (e.g.,
   `catalog-template-4-19.yaml`) generated in the previous step. For each template, it first uses the `opm` tool to render it into a
   temporary, monolithic `catalog-4-19.yaml` file. Note that OCP versions >= 4.17 require an additional `--migrate-level` flag during
   rendering for compatibility. It then immediately decomposes this monolithic file, splitting it into a standard file-based catalog
   structure (directories for bundles, channels, and the package file) inside the `catalog-4-19/` directory. The temporary monolithic
   file is deleted upon completion.
4. **Sort Catalog Entries:** The main `catalog-template.yaml` file's entries are sorted for consistent ordering.
5. **Replace Image URLs:** Development image URLs (e.g., `quay.io/redhat-user-workloads/...`) are replaced with production Red Hat
   URLs (e.g., `registry.redhat.io/...`) to prepare the catalog for production environments.
6. **Format:** The `scripts/format-yaml.sh` script ensures all YAML files are consistently formatted using `yq`.

## Catalog Management

The catalog is managed through automated workflows that update the
`catalog-template.yaml` source file and regenerate version-specific catalogs
for all supported OCP versions (4.14-4.21).

### Updating the Catalog

**When to update:** After a Submariner bundle release completes (stage or prod) in the
submariner-release-management repository.

Use the `update-bundle` target to add or update operator bundles:

```bash
# UPDATE: Rebuild existing version with new SHA (most common use case)
make update-bundle VERSION=0.23.1

# ADD: Add new Y-stream version with new channel
make update-bundle VERSION=0.24.0

# REPLACE: Skip problematic version in upgrade path
make update-bundle VERSION=0.23.2 REPLACE=0.23.1

# AUTO-CONVERT: Convert quay.io pre-release URLs to registry.redhat.io production URLs
make update-bundle VERSION=0.23.1 AUTO_CONVERT=true

# EXPLICIT SNAPSHOT: Use specific snapshot instead of auto-detection
make update-bundle VERSION=0.23.1 SNAPSHOT=submariner-0-23-xxxxx
```

**What the automation does:**

1. Finds the latest passing snapshot from Konflux cluster (or uses provided
   snapshot)
2. Detects scenario automatically (UPDATE/ADD/REPLACE) based on catalog state
3. Updates `catalog-template.yaml` with correct bundle and channel entries
4. Rebuilds all 8 OCP-specific catalogs (4.14-4.21)
5. Validates catalogs with `opm validate`
6. Creates a signed commit with scenario metadata

**After running the automation:**

- Review the commit: `git show`
- Push changes: `git push origin <branch>`
- Create PR: `gh pr create`
- Wait for CI validation (~5-15 min)
- Merge when passing

See [`.agents/workflows/update-catalog.md`](.agents/workflows/update-catalog.md)
for detailed workflow documentation, troubleshooting, and manual workflows for
edge cases.

## Testing

The repository includes comprehensive test coverage with **52 tests** organized into unit and integration test suites, plus GitHub Actions for continuous validation.

### Test Structure

**Test libraries:**
- `scripts/lib/catalog-functions.sh` - 26 extracted pure functions for FBC manipulation (SHA extraction, version validation, bundle/channel queries, scenario detection)
- `scripts/lib/test-helpers.sh` - Bash test framework with assertion helpers (`assert_equals`, `assert_exit_code`, fixture setup/cleanup)

**Test organization:**
- `test/unit/` - **38 unit tests** across 5 test files testing pure functions in isolation:
  - `test-extract-sha.sh` - SHA256 extraction from container image URLs (8 tests)
  - `test-validate-version.sh` - Version format validation and boundary cases (9 tests)
  - `test-bundle-exists.sh` - Bundle query functions (7 tests)
  - `test-channel-exists.sh` - Channel query and validation (8 tests)
  - `test-detect-scenario.sh` - Scenario detection (ADD/UPDATE/REPLACE) (6 tests)

- `test/integration/` - **14 integration tests** across 3 workflow test files:
  - `test-workflow-add.sh` - ADD scenario (new Y-stream version) (7 assertions)
  - `test-workflow-update.sh` - UPDATE scenario (SHA rebuild) (3 assertions)
  - `test-workflow-replace.sh` - REPLACE scenario (skip broken version) (4 assertions)

- `test/fixtures/` - Test data files (catalog templates, snapshot JSON files)

- `test/test-*.sh` - Legacy integration tests (build, fetch-catalog, generate-template, yq-format)

### Running Tests

The following `make` targets are available for testing:

- `make test-scripts`: Runs all tests via `test/test.sh` orchestrator (52 tests: unit tests first for fast feedback, then integration tests). Use `SKIP_AUTH_TESTS=true make test-scripts` for local testing without authentication.
- `make validate-catalogs`: Validates the generated catalogs using `opm` to ensure they are well-formed and all references are correct.
- `make test-images`: Builds, runs, and tests the catalog image. This includes verifying that the image can be served correctly and that the package list is accurate.

All tests are automatically executed on every push and pull request via GitHub Actions.

## Makefile Targets

### Primary Targets

| Target | Description | Usage |
| --- | --- | --- |
| `update-bundle` | Automated workflow to add/update operator bundles with scenario detection | `make update-bundle VERSION=0.23.1` |
| `build-catalogs` | Builds File-Based Catalogs for all 8 supported OCP versions (4.14-4.21) | `make build-catalogs` |
| `validate-catalogs` | Validates all generated catalogs using `opm validate` | `make validate-catalogs` |
| `test-scripts` | Runs the test suite (build, generate-template, format tests) | `make test-scripts` |
| `clean` | Removes build artifacts and temporary files | `make clean` |

### Container Image Targets

| Target | Description |
| --- | --- |
| `build-images` | Builds the OCI image for the generated catalog |
| `run-images` | Runs the catalog OCI image in the background on port 50051 |
| `test-images` | Tests the running catalog image (availability and package list) |
| `stop-images` | Stops any running catalog OCI image instances |

### Development Targets

| Target | Description |
| --- | --- |
| `opm` | Installs the `opm` (Operator Package Manager) binary v1.56.0 |
| `grpcurl` | Installs the `grpcurl` tool v1.9.3 for testing |
| `validate-markdown` | Validates all Markdown documentation files |

## TODOs

- **Fix Bundle Version Inconsistency:** There is a known bug in some upstream bundles where the version in the image label (e.g.,
  `v0.21.0-rc0`) does not match the version in the internal CSV metadata (e.g., `v0.21.0`). This causes the `opm validate` command
  to fail when validating those specific bundles.

- **Channel Naming Convention:** We need to clarify the correct channel naming convention for the Submariner operator.
  - The `submariner-catalog-config-4.19.yaml` from the index container and the current downstream bundle both use `stable`.

    ```text
    submariner-catalog-config-4.19.yaml:
    entries:
    - defaultChannel: stable-0.20
    ```

    ```text
    distgit/containers/submariner-operator-bundle/render_vars.in:
    export BUNDLE_DEFAULT_CHANNEL="stable-${CI_X_VERSION}.${CI_Y_VERSION}"
    export BUNDLE_CHANNELS="stable-${CI_X_VERSION}.${CI_Y_VERSION}"
    ```

  - However, the upstream bundle uses `alpha`.

    ```text
    bundle.Dockerfile.konflux:
    LABEL operators.operatorframework.io.bundle.channel.default.v1=alpha-0.21
    ```

    ```text
    bundle.Dockerfile:
    LABEL operators.operatorframework.io.bundle.channels.v1=alpha-0.21
    LABEL operators.operatorframework.io.bundle.channel.default.v1=alpha-0.21
    ```

  We need to determine which channel (`alpha` or `stable`) should be used consistently.
