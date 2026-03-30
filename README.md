# Submariner Operator FBC

Automates deployment and lifecycle management of File-Based Catalogs (FBC) for the Submariner operator across multiple OpenShift versions using GitOps workflows.

> **Key Terms:** FBC = File-Based Catalog, OCP = OpenShift Container Platform, OLM = Operator Lifecycle Manager, YAML = data serialization format, VPN = Virtual Private Network, GitOps = Git-based infrastructure management, DCO = Developer Certificate of Origin, CI = Continuous Integration, PR = Pull Request, Konflux = Red Hat CI/CD platform. See [Glossary](#glossary) for full definitions.

> **Audience:** Red Hat employees and partners with Konflux access. Red Hat subscription required for accessing released bundles at registry.redhat.io.

**What is FBC?** A modern declarative YAML format for distributing Kubernetes operators via OLM. Unlike legacy index images, FBCs enable GitOps workflows and multi-version support by expressing operator bundles (versioned packages), channels (upgrade paths), and metadata as declarative YAML files.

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
- [Production Catalog Extraction](#production-catalog-extraction)
- [Testing](#testing)

**Help:**

- [Troubleshooting](#troubleshooting)
- [Glossary](#glossary)

## Prerequisites

**Authentication (required for most workflows):**

- **Konflux cluster access** (required for snapshot queries; optional for local-only builds):

  ```bash
  oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/
  ```
- **Registry authentication** (requires Red Hat subscription): `podman login registry.redhat.io`
- **GitHub CLI**: `gh auth login` (required for PR creation)
- **Git configuration** (required for DCO sign-offs): Ensure `git config user.name` and `git config user.email` are set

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
# Verify authentication
oc whoami --show-server                    # Should show Konflux cluster URL
gh auth status                             # Should show GitHub authentication status
git config user.name && git config user.email  # Required for DCO sign-offs

# Check registry authentication (suppress stderr)
REGISTRY_LOGIN=$(podman login --get-login registry.redhat.io 2>/dev/null)
[ -n "$REGISTRY_LOGIN" ] && echo "Registry: authenticated" || echo "Registry: run 'podman login registry.redhat.io'"

# Verify environment (opm auto-installation uses these)
# Note: For persistence across sessions, add to ~/.bashrc or ~/.zshrc
export DOCKER_CONFIG="${DOCKER_CONFIG:-$HOME/.docker}"  # Used by opm for registry auth

# Verify critical tools are installed
command -v gh >/dev/null || echo "WARNING: gh (GitHub CLI) not found - required for PR creation"
command -v yq >/dev/null || echo "WARNING: yq not found - required for YAML processing"
command -v skopeo >/dev/null || echo "WARNING: skopeo not found - required for registry operations"
command -v jq >/dev/null || echo "WARNING: jq not found - required for JSON processing"
command -v go >/dev/null || echo "WARNING: go not found - required for platform detection during opm installation"
./bin/opm version >/dev/null 2>&1 && echo "opm v1.56.0 installed" || echo "WARNING: opm not found - run 'make opm' to install v1.56.0"
```

## Quick Start

**Initial Setup:**

1. Verify release is completed in submariner-release-management (stage or prod)
2. Ensure you're in the repository root: `cd ~/konflux/submariner-operator-fbc`
3. Create a feature branch: `git checkout -b 0.22.1-stage` (pattern: `0.<MINOR>.<PATCH>-stage` or `-prod`)

**Add or update Submariner bundles:**

> **Key concepts:** A [Y-stream](#glossary) (e.g., 0-22) is a minor version series covering all patches (0.22.0, 0.22.1, etc.). A [snapshot](#glossary) is a Konflux build output containing component images and test results.

> **About scenarios:** The script auto-detects your workflow scenario based on catalog state:
> - **UPDATE** = Version exists, rebuild with new SHA (most common)
> - **ADD** = New version doesn't exist in catalog
> - **REPLACE** = Skip a broken version using OLM skipRange

```bash
# UPDATE: Rebuild existing version with new SHA (most common)
make update-bundle VERSION=0.22.1

# ADD: Add new version to catalog
make update-bundle VERSION=0.22.2

# REPLACE: Skip a broken version using skipRange to jump to the next version
# Use when a released version (e.g., 0.22.2) failed tests or had critical bugs
# VERSION is the new version to release; REPLACE is the broken version to skip
# This allows users to upgrade directly from 0.22.1 to 0.22.3, skipping 0.22.2
make update-bundle VERSION=0.22.3 REPLACE=0.22.2

# SNAPSHOT: Use explicit snapshot instead of auto-detection
make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894

# Optional: Skip catalog rebuild during template testing (faster iteration)
SKIP_BUILD_CATALOGS=true make update-bundle VERSION=0.22.1
```

**What `make update-bundle` does (automatic):**

1. **Query** the latest passing Konflux snapshot for the Y-stream (or use `SNAPSHOT=` override)
2. **Detect** your scenario: UPDATE (version exists), ADD (new version), or REPLACE (skip broken version)
3. **Convert** released bundles from quay.io to registry.redhat.io URLs
4. **Enforce** single Y-stream constraint for unreleased bundles (removes unreleased bundles from other Y-streams)
5. **Update** `catalog-template.yaml` with bundle and channel entries for your scenario
6. **Rebuild** catalogs for all OCP versions and format YAML
7. **Validate** `catalog-template.yaml`, catalogs, and opm compliance
8. **Create** signed-off commit with scenario metadata

**Expected output after successful completion:**
- ✓ New commit created with DCO sign-off (verify: `git log -1 --oneline`)
- ✓ Modified files: `catalog-template.yaml` and `catalog-4-*/` directories
- ✓ Terminal shows "✅ Update complete!" with no ERROR messages
- ✓ Validation passed for all catalogs

**Next steps:** Review changes (`git show`), push, create PR (`gh pr create`), wait for CI (~5-15 min), then merge.

**Post-merge verification** (~15-30 min for snapshots):
```bash
# Verify all OCP versions show TestPassed
for VERSION in 14 15 16 17 18 19 20 21; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp \
    | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== OCP 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant \
    -o jsonpath='{.metadata.annotations["test.appstudio.openshift.io/status"]}' \
    | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

See [update-catalog.md](.agents/workflows/update-catalog.md) for step-by-step workflow instructions.

## Which Workflow Do I Need?

**Common tasks:**

- **Adding or updating Submariner bundles** (most common): [update-catalog.md](.agents/workflows/update-catalog.md)
- **Adding support for new OCP version**: [add-ocp-version.md](.agents/workflows/add-ocp-version.md)

> **Note:** The manual URL sync workflow ([update-prod-url.md](.agents/workflows/update-prod-url.md)) is deprecated.
> The `update-bundle` script handles URL conversion automatically.

## Makefile Targets

### Main Workflow

| Target | Description | Usage |
| --- | --- | --- |
| `update-bundle` | Add/update bundles with scenario detection | `make update-bundle VERSION=<version> [SNAPSHOT=...] [REPLACE=...]` |

**Optional flags:** Skip catalog rebuild for template-only edits during testing:

```bash
SKIP_BUILD_CATALOGS=true make update-bundle VERSION=0.22.1
```

### Catalog Operations

| Target | Description | Usage |
| --- | --- | --- |
| `build-catalogs` | Build catalogs for all supported OCP versions (see drop-versions.json) | `make build-catalogs` |
| `validate-catalogs` | Validate catalog structure with opm | `make validate-catalogs` |
| `fetch-catalog` | Extract production catalog (defaults: OCP_VERSION=4.21, PACKAGE=submariner) | `make fetch-catalog [OCP_VERSION=<version>] [PACKAGE=<package>]` |
| `extract-image` | Extract container image filesystem contents (defaults to current directory) | `make extract-image IMAGE=<image> [OUTPUT_DIR=<path>]` |

### Container Image Operations

| Target | Description | Usage |
| --- | --- | --- |
| `build-image` | Build OCI catalog image | `make build-image` |
| `run-image` | Build and run catalog image on port 50051 (stops existing first) | `make run-image` |
| `test-image` | Build, run, and test catalog image | `make test-image` |
| `stop-image` | Stop running catalog image | `make stop-image` |

### Test Targets

| Target | Description | Usage |
| --- | --- | --- |
| `test` | Run unit + integration tests (~20s) | `make test` or `SKIP_AUTH_TESTS=true make test` |
| `test-e2e` | Run end-to-end tests (~45s, requires cluster) | `make test-e2e` |

### Linting

| Target | Description | Usage |
| --- | --- | --- |
| `shellcheck` | Lint shell scripts | `make shellcheck` |
| `mdlint` | Lint Markdown files | `make mdlint` |
| `yamllint` | Lint YAML files | `make yamllint` |
| `lint` | Run all linting | `make lint` |
| `ci` | Run catalog validation, linting, and tests (skips e2e) | `make ci` |

### Tool Installation

| Target | Description | Usage |
| --- | --- | --- |
| `opm` | Install `opm` v1.56.0 (Operator Package Manager) | `make opm` |
| `grpcurl` | Install `grpcurl` v1.9.3 (gRPC testing tool) | `make grpcurl` |

### Utilities

| Target | Description | Usage |
| --- | --- | --- |
| `clean` | Clean build/test artifacts and restore from git | `make clean` |

## Repository Structure

```text
submariner-operator-fbc/
├── catalog-template.yaml       # Source template (edit this)
├── catalog-4-14/ ... 4-21/     # Generated catalogs (do not edit; CI builds via Tekton for 4-16+)
├── drop-versions.json          # OCP version filtering config
├── catalog.Dockerfile          # OCI catalog image build
├── Makefile                    # Build automation
├── CLAUDE.md                   # Claude Code project instructions
├── DCO                         # Developer Certificate of Origin
├── LICENSE                     # Apache 2.0 license
├── OWNERS                      # GitHub approvers and reviewers
├── .gitignore                  # Git ignore patterns
├── .yamllint                   # YAML linting config
├── .markdownlint.yml           # Markdown linting config
├── bin/                        # Downloaded tools (opm v1.56.0, grpcurl v1.9.3)
├── scripts/                    # Bundle automation and rendering
│   ├── update-bundle.sh        # Main workflow automation script
│   ├── render-catalog.sh       # Catalog rendering with opm
│   ├── format-yaml.sh          # YAML formatting utilities
│   ├── fetch-catalog-containerized.sh  # Extract production catalogs
│   ├── generate-catalog-template.sh    # Generate OCP-specific templates
│   ├── image-extract.sh        # Extract container image filesystems
│   ├── reset-test-environment.sh       # Reset test state
│   └── lib/                    # Shared functions
├── build/
│   └── build.sh                # Catalog generation orchestrator
├── .agents/workflows/          # Workflow documentation (update-catalog.md, add-ocp-version.md, update-prod-url.md)
├── .github/workflows/          # CI automation (markdownlint, shellcheck, test, validate, yamllint)
├── .tekton/                    # Konflux pipelines (per-OCP-version for 4-16 through 4-21)
│   └── images-mirror-set.yaml  # Image mirroring configuration (4KB limit)
└── test/                       # Test suites with dedicated READMEs
    ├── unit/                   # Unit tests
    ├── integration/            # Integration tests
    ├── e2e/                    # End-to-end workflow tests
    ├── lib/                    # Shared test infrastructure
    └── test.sh                 # Test runner
```

## Catalog Generation

The `make build-catalogs` command:

1. **Filters** `catalog-template.yaml` by OCP version using `drop-versions.json`
   - Excludes bundles below the minimum [Y-stream](#glossary) as configured in drop-versions.json
   - Creates temporary OCP-version-specific `catalog-template-4-*.yaml` files
   - Example: OCP 4.19 with minimum Y-stream 0-19 excludes versions below 0.19.0 (like 0.18.x) and includes all
     versions from 0.19.0 onward
2. **Renders** templates with `opm alpha render-template`
   - Uses `--migrate-level=bundle-object-to-csv-metadata` flag for OCP ≥4.17
   - Splits output into `catalog-*/bundles/`, `catalog-*/channels/`, `catalog-*/package.yaml`
3. **Converts** bundle URLs from quay.io workspace to registry.redhat.io production (preserving SHA digests)
4. **Formats** YAML files and removes temporary template files

Validate with `make validate-catalogs`.

## Production Catalog Extraction

To compare your changes against what's currently deployed or debug production issues, download Red Hat's deployed catalog:

```bash
make fetch-catalog OCP_VERSION=4.21 PACKAGE=submariner
# Output: submariner-catalog-config-4.21.yaml
```

Compare this against your local catalog build to verify your changes match production expectations.

## Testing

The test suite includes three test categories:

- **Unit tests** (~2s): Fast, isolated tests with no external dependencies
- **Integration tests** (~4-5s): Realistic scenarios with strategic mocking of external APIs
- **E2E tests** (~45s): Real Konflux cluster and registry access (requires authentication)

Run `make test` for unit + integration (~20s total, no cluster required) or `make test-e2e` for end-to-end tests.

> **Note:** To skip authentication-required tests in specific scripts: `SKIP_AUTH_TESTS=true make test`

## Troubleshooting

Solutions to common errors encountered during catalog builds and workflow execution.

### Common Errors

#### VPN Connection Issues

```text
Error: Failed to access registry.redhat.io
Error: x509: certificate signed by unknown authority
```

See [Prerequisites](#prerequisites) for VPN and authentication setup.

#### Authentication Failures

```text
error: You must be logged in to the server (Unauthorized)
unauthorized: access to the requested resource is not authorized
```

Verify authentication (see [Prerequisites](#prerequisites) for authentication commands):

- Cluster: Run `oc whoami --show-server` to check status (re-login if expired)
- Registry: Requires Red Hat subscription for registry.redhat.io access

#### Invalid Version Format

```text
✗ ERROR: Invalid version format '$VERSION' (expected X.Y.Z, e.g., 0.22.1)
```

Verify VERSION argument format: `0.22.1` (not `v0.22.1`)

#### Snapshot Issues

```text
✗ ERROR: No push-event snapshot found for version X-Y
✗ ERROR: Snapshot <snapshot-name> not found
✗ ERROR: Bundle component <component-name> not found in snapshot
✗ ERROR: Snapshot has no test status (may still be building)
✗ ERROR: Snapshot has tests that are not TestPassed
```

- Wait for Konflux build to complete
- Check snapshot status: `oc get snapshot $SNAPSHOT -n submariner-tenant -o yaml`
- Verify snapshot name is correct (must match Y-stream: `submariner-0-<minor>-<suffix>`)
- Verify bundle component exists for the version (e.g., `submariner-bundle-0-22` for 0.22.x versions)
- Use explicit snapshot: `make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894`

#### Validation Failures

```text
✗ Validation failed: catalog-4-21/
```

- Verify no manual edits to `catalog-4-*/` directories
- Rebuild catalogs: `make build-catalogs validate-catalogs`
- Check template syntax: `yq eval catalog-template.yaml`

#### Bundle Image Errors

```text
✗ ERROR: Could not extract SHA from bundle image
✗ ERROR: Pipeline produced invalid YAML
```

- Verify bundle image URL format: `registry.redhat.io/path@sha256:<64-hex-chars>`
- Check for manual edits to `catalog-template.yaml` that may have corrupted YAML structure
- Re-run with explicit snapshot: `make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-xxxxx`

#### Test Failures (Local Development)

```text
ERROR: Required tool not found: oc
ERROR: Cannot access registry.redhat.io via skopeo
```

- Install missing tools (see [Prerequisites](#prerequisites))
- Skip authentication-required tests (see [Testing](#testing) section tip)

#### REPLACE Scenario Errors

```text
✗ ERROR: Cannot replace - version X.Y.Z not found in catalog
✗ ERROR: Cannot replace - version X.Y.Z already exists in catalog
```

- The `REPLACE=` parameter must specify an existing broken bundle (e.g., 0.21.0)
- The `VERSION=` parameter must specify a new bundle that doesn't exist yet (e.g., 0.21.2)
- Check `catalog-template.yaml` for current versions

#### Script Location Errors

```text
error: Script must be run from the base of the repository.
```

- Ensure you're in the repository root: `cd ~/konflux/submariner-operator-fbc`
- Verify with: `basename "$PWD"` (should show `submariner-operator-fbc`)
- Some scripts check execution location and fail if run from subdirectories

#### Tool Installation Errors

```text
yq could not be found, please install it.
✗ opm installation failed
✗ ERROR: opm binary not found at ./bin/opm after make
```

- Install missing tools (see [Prerequisites](#prerequisites))
- For opm: Run `make opm` to auto-install v1.56.0
- Verify installation: `./bin/opm version` or `make opm`

### Known Constraints

#### Mirror File Size Limit (4096 bytes)

**What happens:** Only one unreleased Y-stream allowed at a time.

**Why:** Unreleased bundles use temporary quay.io workspace URLs that require mirror entries for cluster access. Each Y-stream needs ~9 mirror entries (bundle + 8 component images). Released bundles use registry.redhat.io URLs and don't need mirrors.

**Technical constraint:** Tekton task result limits `.tekton/images-mirror-set.yaml` to 4096 bytes.

**Automatic handling:** `make update-bundle` enforces this by:

- Converting released bundles to registry.redhat.io (removes their mirror entries)
- Removing unreleased bundles from other Y-stream versions when adding/updating

```text
ℹ️  Removing unreleased bundle from Y-stream 0-21: submariner.v0.21.0
```

No action required - this is expected behavior.

## Glossary

### Version Notation

- `0.X.Y` (semver): Bundle names (e.g., `submariner.v0.22.1`)
- `0-X-SUFFIX` (dashed): snapshot names with 5-character alphanumeric suffix (e.g., `submariner-0-22-r6894`) or full timestamp
  (e.g., `submariner-0-22-20260326-225632-000`)
- `0-X` (Y-stream): Minor version series (the MINOR in 0.MINOR.PATCH semver) - one Y-stream covers all patch releases
  (e.g., `submariner-bundle-0-22` for 0.22.0, 0.22.1, 0.22.2, etc.)

### Core Concepts

- **Operator**: Kubernetes extension that automates application management
- **Manifests**: YAML files defining Kubernetes resources (deployments, services, roles, etc.) packaged in operator bundles
- **CRDs**: Custom Resource Definitions - Kubernetes API extensions that define new resource types for operators to manage
- **CSV**: ClusterServiceVersion - OLM metadata file describing an operator version, its requirements, and installation details
- **Bundle**: Versioned package containing operator manifests, CRDs, CSV, and metadata
- **Component images**: Container images that make up an operator deployment (e.g., operator image, webhook image, agent images)
- **Channel**: Upgrade path defining which bundle versions can replace each other (e.g., `stable-0.22`)
- **skipRange**: OLM metadata allowing direct upgrades across multiple versions (e.g., `>=0.16.0 <0.17.6` allows upgrading from
  any 0.16.x directly to 0.17.6)
- **replaces**: OLM metadata field specifying which bundle version this version replaces in the upgrade path
- **scenario**: Workflow detection mode for bundle operations - UPDATE (rebuild existing version), ADD (add new version),
  or REPLACE (skip broken version and release next version)
- **broken version**: Bundle that failed Konflux tests or contains critical bugs, requiring skipRange replacement with next version
- **stage/prod**: Branch naming convention for releases - `-stage` indicates pre-release testing, `-prod` indicates production release
- **sign-off**: Git commit requirement for DCO (Developer Certificate of Origin) - added with `git commit -s` flag
- **Container image**: OCI-compliant package containing application binaries, libraries, and metadata - referenced by SHA digest in bundles
- **Registry**: Container image storage service - quay.io for unreleased, registry.redhat.io for production bundles
- **Push-event snapshot**: Automatic Konflux build triggered by git push to main branch - used for automatic catalog updates and release workflows
- **OLM**: Operator Lifecycle Manager - Kubernetes component managing operator installation and upgrades
- **OLM schemas**: FBC uses standardized schema types - `olm.package` (package metadata), `olm.channel` (upgrade path),
  `olm.bundle` (bundle reference), `olm.template.basic` (template with variable substitution)
- **Mirror/Mirroring**: Container image replication from quay.io workspace to cluster-accessible registries (required for unreleased bundles)
- **Mirror set**: Configuration file (`.tekton/images-mirror-set.yaml`) mapping workspace URLs to accessible locations; limited to 4096 bytes (constrains catalog to one unreleased Y-stream)
- **GitOps**: Declarative infrastructure management using Git as the source of truth - changes merged to main are automatically applied
- **DCO**: Developer Certificate of Origin - sign-off certifying you have rights to submit code (required for all commits via `git commit -s`)
- **Released bundle**: Bundle published to registry.redhat.io production registry (permanent URLs, no mirrors needed)
- **Unreleased bundle**: Bundle in quay.io workspace registry (temporary URLs, requires mirror entries)

### Abbreviations

- **FBC**: File-Based Catalog (YAML format for operator distribution)
- **OCP**: OpenShift Container Platform
- **PR**: Pull Request - GitHub code review and merge workflow
- **SHA**: Secure Hash Algorithm digest uniquely identifying container images
- **OCI**: Open Container Initiative - standard for container image formats
- **CI**: Continuous Integration - automated testing and validation of code changes
- **CD**: Continuous Deployment - automated deployment of validated code changes
- **CI/CD**: Combined practice of continuous integration and deployment
- **VPN**: Virtual Private Network - Red Hat corporate VPN blocks registry.redhat.io access for security
- **YAML**: YAML Ain't Markup Language - human-readable data serialization format used for FBC catalogs and manifests
- **JSON**: JavaScript Object Notation - data serialization format used for structured data exchange

### Tools & Platforms

- **Kubernetes**: Container orchestration platform that manages application deployment, scaling, and operations
- **OpenShift**: Red Hat's enterprise Kubernetes distribution with additional developer and operational features
- **GitHub**: Version control platform for Git repositories, code review, and collaboration
- **gh**: GitHub CLI - command-line tool for creating PRs and managing GitHub workflows
- **oc**: OpenShift CLI - command-line tool for interacting with Konflux cluster and Kubernetes resources
- **opm**: Operator Package Manager - CLI for building and validating FBC catalogs
- **grpcurl**: gRPC testing tool - command-line client for testing catalog server endpoints
- **skopeo**: Container image inspection and manipulation tool
- **podman**: Container engine for building and running OCI images
- **Tekton**: Kubernetes-native CI/CD framework used by Konflux
- **go**: Programming language - used for platform detection during tool installation (via `go env GOOS` and `go env GOARCH`)
- **npm**: Node.js package manager - provides `npx` for running markdownlint during CI linting

### Konflux & Registry

- **Konflux**: Red Hat's internal CI/CD platform for building and testing operators (requires Red Hat employee access)
- **Snapshot**: Konflux build output containing one or more component images with metadata, test results, and test status annotations (TestPassed/BuildPLRInProgress/other statuses) critical for workflow decisions
- **Workspace registry**: Container registry namespace for pre-release builds (quay.io/redhat-user-workloads/submariner-tenant)
- **quay.io**: Temporary workspace registry (pre-release bundles)
- **registry.redhat.io**: Production registry (released bundles)
