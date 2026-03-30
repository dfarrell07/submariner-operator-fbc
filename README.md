# Submariner Operator FBC

Automates the FBC deployment and lifecycle management for Submariner across multiple OpenShift versions using GitOps.

**What is FBC?** File-Based Catalog is a declarative YAML format for distributing Kubernetes operators via the Operator Lifecycle Manager (OLM), enabling GitOps workflows and multi-version support across OpenShift releases.

## Prerequisites

**Auth:**

- Konflux: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`
- registry.redhat.io: `podman login` (requires Red Hat subscription)
- GitHub: `gh auth login`
- Git: set `user.name` and `user.email`

**Tools:** `oc`, `gh`, `git`, `make`, `podman`, `skopeo`, `bash`, `opm` v1.56.0 (`make opm`)

**Additional tools:** `curl`, `jq`, `yq`, `grep`, `awk`, `sed`, `csplit`, `timeout`, `find`, `cat`, `tar`, `sort`, `tr`, `mktemp`, `mkdir`, `chmod`, `realpath`, `basename`, `printf`

**CI only:** `yamllint`, `shellcheck`, `npm`

**⚠️ VPN:** Disconnect Red Hat VPN before running `make build-catalogs`, `make update-bundle`, or `podman login registry.redhat.io` (the VPN blocks registry.redhat.io)

**Verify:** `make opm && command -v jq yq podman skopeo >/dev/null && oc whoami && gh auth status && git config user.name`

## Quick Start

```bash
# Scenarios auto-detected: UPDATE (rebuild), ADD (new), REPLACE (skip broken)
make update-bundle VERSION=0.22.1                          # UPDATE (most common)
make update-bundle VERSION=0.22.2                          # ADD
make update-bundle VERSION=0.22.3 REPLACE=0.22.2           # REPLACE
make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-20260326-225632-000  # Explicit snapshot
```

**After the script creates a commit:**

1. Review: `git show`
2. Create branch: `git checkout -b 0.22.1-stage` (use version from step above)
3. Push: `git push origin 0.22.1-stage`
4. Create PR: `gh pr create --title "Update catalog with bundle v0.22.1" --body "Snapshot: <name>"`
5. Wait for CI (~5-15 min): `gh pr checks`
6. Merge: `gh pr merge --squash`
7. Post-merge: Verify snapshots (see [section 5](.agents/workflows/update-catalog.md#5-verify-konflux-snapshots), ~15-30 min)

## Which Workflow Do I Need?

**Submariner bundle released (0.X.Y)?** → [update-catalog.md](.agents/workflows/update-catalog.md)

**Red Hat released new OCP version (4.X)?** → [add-ocp-version.md](.agents/workflows/add-ocp-version.md)

*Note: [update-prod-url.md](.agents/workflows/update-prod-url.md) is deprecated; automatic URL conversion is now handled by `update-bundle`.*

## Makefile Targets

### Workflows

| Target | Description |
| --- | --- |
| `update-bundle` | Add/update bundles (auto-detects scenario); see Quick Start for usage |
| `build-catalogs` | Build catalogs for all OCP versions |
| `validate-catalogs` | Validate catalog structure with opm |
| `fetch-catalog` | Extract production catalog (`OCP_VERSION=<ver> PACKAGE=<pkg>`) |

### Testing & Quality

| Target | Description |
| --- | --- |
| `test` | Run unit + integration tests (~90s) |
| `test-e2e` | E2E tests (~45s, requires cluster) |
| `shellcheck` | Lint shell scripts |
| `mdlint` | Lint markdown files |
| `yamllint` | Lint YAML files |
| `lint` | Run all linting (shell + Markdown + YAML) |
| `ci` | Full validation: catalogs + linting + tests |

### Images & Tools

| Target | Description |
| --- | --- |
| `build-image` | Build catalog image |
| `run-image` | Build and run image on port 50051 |
| `test-image` | Build, run, and test image |
| `stop-image` | Stop running image |
| `extract-image` | Extract image to filesystem (`IMAGE=<img> [OUTPUT_DIR=<dir>]`) |
| `opm` | Ensure opm v1.56.0 is installed |
| `grpcurl` | Ensure grpcurl v1.9.3 is installed |
| `clean` | Clean build/test artifacts and restore from git |

## Repository Structure

- **Template:** `catalog-template.yaml` (editable) → auto-generates `catalog-4-14/` through `catalog-4-21/` (read-only)
- **Scripts:** `scripts/update-bundle.sh` (workflow), `scripts/render-catalog.sh` (builder)
- **Config:** `drop-versions.json` (OCP mappings), `.tekton/` (Konflux pipelines for 4-16+)

**Catalog generation:** `make build-catalogs` filters the template per OCP version, renders with `opm alpha render-template`, converts URLs (quay.io → registry.redhat.io), and formats YAML.

## Troubleshooting

**VPN blocks `registry.redhat.io`** → Disconnect Red Hat VPN (see Prerequisites)

**"No push-event snapshot found"** → Wait for Konflux build (`oc get snapshot $SNAPSHOT -n submariner-tenant`) or use explicit: `make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-20260326-225632-000`

**"Cannot replace - version not found"** → `REPLACE=` must be a broken bundle in the catalog; `VERSION=` is the new bundle. Check `catalog-template.yaml`.

**"Invalid version format"** → VERSION must be X.Y.Z format (e.g., 0.22.1, not v0.22.1)

**"Template SHA ≠ catalogs"** → Re-run `make build-catalogs`; verify no manual edits to catalog-4-*

**OPM validation fails** → Check bundle version mismatches, verify image accessible, run `make validate-catalogs` for details

## Glossary

- **FBC (File-Based Catalog)**: Declarative YAML format for distributing Kubernetes operators via OLM
- **OLM (Operator Lifecycle Manager)**: Kubernetes component managing operator installation and upgrades
- **GitOps**: Deployment approach using Git as single source of truth for declarative infrastructure
- **Konflux**: Red Hat's CI/CD build platform for containerized applications
- **OCP**: OpenShift Container Platform (versions 4-14 through 4-21; Konflux pipelines for 4-16+)
- **Version notation**:
  - Bundles: `0.X.Y` format (e.g., `submariner.v0.22.1`)
  - Snapshots: `submariner-0-X-YYYYMMDD-HHMMSS-NNN` format (e.g., `submariner-0-22-20260326-225632-000`)
  - Y-stream: `0-X` format (e.g., `submariner-bundle-0-22`)
- **Bundle**: Versioned operator package containing metadata, CRDs, and deployment manifests
- **Scenario**: UPDATE (rebuild), ADD (new), REPLACE (skip broken)
- **Mirror**: Image mirror configuration allowing unreleased quay.io workspace images to be accessed via registry.redhat.io during testing (ImageDigestMirrorSet)
- **Snapshot**: Konflux build output artifact containing component images
