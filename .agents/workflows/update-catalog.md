# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

**Access & Environment:**

- Konflux cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`
- Repo root: `cd ~/konflux/submariner-operator-fbc`
- GitHub repository write permissions (for creating PRs)
- Release completed in submariner-release-management
- Registry authentication: `podman login registry.redhat.io` (requires Red Hat subscription)

**Required Tools:**

- `oc` (OpenShift CLI)
- `gh` (GitHub CLI, authenticated: `gh auth login`)
- `podman` (Container runtime, for catalog rendering)
- `skopeo` (Container inspection, for bundle release verification)
- `make`, `curl`, `jq`, `yq`, `grep`, `awk`, `sed`
- `git` (for version control)
- `csplit`, `timeout` (typically pre-installed on Linux)
- Standard utilities: `find`, `cat`, `tar`, `sort` (with --version-sort), `tr`, `mkdir`, `chmod`, `mktemp` (pre-installed on Linux)

## Automated Workflow (Recommended)

For most use cases, use the automated script:

```bash
make update-bundle VERSION=0.22.1                          # UPDATE: rebuild with new SHA (most common)
make update-bundle VERSION=0.22.2                          # ADD: new version
make update-bundle VERSION=0.22.3 REPLACE=0.22.2           # REPLACE: skip broken 0.22.2, release 0.22.3
make update-bundle VERSION=0.22.1 SNAPSHOT=submariner-0-22-r6894  # SNAPSHOT: explicit build
```

**What the script does automatically:**

1. Finds latest passing snapshot from Konflux (or uses `SNAPSHOT=` parameter)
2. Detects scenario (UPDATE/ADD/REPLACE) based on catalog state
3. Updates `catalog-template.yaml` with bundle and channel entries
4. Rebuilds all OCP catalogs (one per supported version in drop-versions.json)
5. Runs `opm validate` on all catalogs
6. Formats YAML files
7. Creates signed-off commit with scenario metadata
8. Enforces mirror Y-stream constraint (only one unreleased Y-stream allowed due to 4KB limit)

**After the script completes successfully:**

The script creates a signed-off commit. Review and push:

```bash
git show  # Review the commit
```

Then continue to [Verify CI and Merge](#4-verify-ci-and-merge) for:

- Pushing changes
- Creating pull request
- Waiting for CI validation
- Merging when tests pass
- Post-merge Konflux snapshot verification

---

## Manual Workflow (Special Cases Only)

Use this only for edge cases or automation troubleshooting.

**Prerequisites:** Same as automated workflow (cluster access and repo root), plus:

- Ability to manually fetch snapshots from release files
- Comfort editing YAML files directly

## 1. Get Bundle Image and Snapshot

```bash
# Determine snapshot name from submariner-release-management release files
# Y-stream format: submariner-0-21-xxxxx (e.g., for any v0.21.x release, use Y-stream 0-21)
SNAPSHOT=submariner-0-21-xxxxx  # Replace with actual snapshot name from release commit

# Extract bundle image from snapshot
oc get snapshot $SNAPSHOT -n submariner-tenant \
  -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-21")].containerImage}'
```

Note: Adjust component name `submariner-bundle-0-21` to match your version's Y-stream.

## 2. Edit catalog-template.yaml

All scenarios use this structure - adapt based on your case:

```yaml
# Channel entry (in stable-0.X channel)
- name: submariner.v0.X.Y
  replaces: submariner.v0.X.Z
  skipRange: '>=0.X.0 <0.X.Y'

# Bundle entry (end of file, before schema: olm.template.basic)
- name: submariner.v0.X.Y
  image: <bundle-image-from-step-1>
  schema: olm.bundle
```

**For NEW versions (ADD):** Add both entries above
**For UPDATES:** Change `image` SHA only
**For REPLACEMENTS:** Update `name` and `skipRange` to skip broken version
(e.g., 0.22.1 → 0.22.2 to skip problematic 0.22.1)

## 3. Build, Validate, Create PR

Build, validate, and test catalogs (~2-5 min):

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs validate-catalogs test
```

Verify expected file changes (`git status --short`):

- **ADD**: ~17 files (1 template + bundle files + channel files across all catalog-* directories)
- **UPDATE**: ~9 files (1 template + bundle files across all catalog-* directories)
- **REPLACE**: Variable (depends on affected catalog versions)

**Note:** File counts vary based on OCP version compatibility (drop-versions.json filters bundles per version).
Mirror file updates (.tekton/images-mirror-set.yaml) add 1 file if Y-stream changes.

Create branch and commit:

```bash
# Branch naming: 0.<minor>.<patch>-stage or 0.<minor>.<patch>-prod
# Example for version 0.21.2: 0.21.2-stage
git checkout -b 0.21.2-stage
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle v0.21.2 stage" -m "Snapshot: submariner-0-21-abc123"
git push origin 0.21.2-stage
```

Create pull request:

```bash
gh pr create --title "Update catalog with bundle v0.21.2 stage" \
  --body "Snapshot: submariner-0-21-abc123"
```

## 4. Verify CI and Merge

Wait for CI checks to complete (~5-15 min), then verify:

```bash
gh pr checks
```

Inspect the build and the configured `submariner-fbc-operator-<OCP-ID>` and
`submariner-fbc-standard-<OCP-ID>` results. A fork-provenance rejection needs its
specific policy diagnosis; do not dismiss every standard failure as noise.
Respect the repository's required checks at the actual PR head before merging.
PR checks do not qualify the eventual merged push snapshot for release.

## 5. Verify the exact Konflux snapshots

Wait for the merged source's push builds. Record each active applicable target's
build, source commit, snapshot and immutable catalog image. Generated retired
catalog directories are not release targets. Use the active scope from
release-management's `scripts/lib/fbc-scope.sh`, narrowed to catalogs containing
the intended bundle, rather than a hard-coded directory/version count.

For each recorded candidate, inspect the complete Snapshot:

```bash
SNAPSHOT=submariner-fbc-4-19-YYYYMMDD-HHMMSS-000  # Exact candidate from its build
oc get snapshot "$SNAPSHOT" -n submariner-tenant -o json | jq '{
  name: .metadata.name, application: .spec.application,
  components: .spec.components, conditions: .status.conditions,
  tests: (.metadata.annotations["test.appstudio.openshift.io/status"] | fromjson)
}'
```

Require the expected application/component, merged source revision and digest;
`AppStudioIntegrationStatus=True/Finished` and
`AppStudioTestSucceeded=True/Passed`; and completion timestamps/results for both
configured scenarios. A retained `BuildPLRInProgress` marker is usable only with
completion evidence and the successful aggregate verdict. Completed warnings can
be accepted with that verdict. An unfinished marker alone is not a pass.

Verify actual image contents against pinned catalog source and the approved
bundle/operand digests. Keep the approved component-stage snapshot fixed.
Release-management's current verifier can prefer an older PaC push snapshot over
a newer manual rebuild at the same source SHA; compare its reported snapshot
identity with the candidate before relying on its green result.

Snapshot success is distinct from managed release-policy acceptance and actual
operator installation. Inspect whether installation ran, which channel/bundle it
selected and the cluster version. A nonexistent channel can lead to a successful
scenario that skipped installation. The package default can select a different
Submariner stream; QE must explicitly select the intended `stable-0.X` channel
and `submariner.v0.X.Y` CSV.

Continue with release-management's
[stage preparation](https://github.com/stolostron/submariner-release-management/blob/main/.agents/workflows/create-fbc-stage-release.md)
and
[QE handoff](https://github.com/stolostron/submariner-release-management/blob/main/.agents/workflows/share-with-qe.md).
An accessible snapshot image is not proof that its stage Release succeeded.

## Note: Automatic URL Conversion

The `update-bundle.sh` script automatically converts released bundles from quay.io to
registry.redhat.io URLs during every run (via `audit_bundle_urls()` and `convert_released_bundles()`
functions). Manual URL updates are rarely needed - only for bundles added before this feature
or if auto-conversion fails. See [update-prod-url.md](update-prod-url.md) for details.

## Important Constraints

### Mirror File Size Limit (4096 bytes)

`.tekton/images-mirror-set.yaml` is limited to 4096 bytes (Tekton task result limit).
**Only one unreleased Y-stream allowed in mirrors at a time.**

The `update-bundle` script handles this automatically:

- Detects your bundle's Y-stream
- **Released bundles** → auto-converts to registry.redhat.io (mirrors not needed)
- **Unreleased bundles from other Y-streams** → automatically removed with warning

The cleanup is atomic: if adding a v0.22.x bundle, all unreleased v0.23.x bundles are automatically removed
to ensure only one unreleased Y-stream exists at a time.

## Troubleshooting

### Snapshot not found

`No push-event snapshot found` → Verify release completed; check cluster login; use explicit `SNAPSHOT=submariner-X-Y-xxxxx`

### Network/Registry Access

Distinguish an authentication rejection (`401`) from DNS, connection or timeout
errors. A developer's local registry login does not supply a Konflux task's
credentials. For an integration task such as `get-unreleased-bundle`, inspect
the exact failed run, its service account and credential initialization.

Confirm the existing registry secret is usable without printing credential data,
check for conflicting linked credentials, and inspect `secrets` on
`konflux-integration-runner`. The
[Konflux registry guide](https://konflux-ci.dev/docs/testing/integration/accessing-private-repositories/)
requires additional registry credentials to be linked to that account. A mount
link supplies task authentication; an `imagePullSecrets`-only link is not equivalent.
If the missing link is the demonstrated cause, preserve existing links and persist
the additive repair in the tenant configuration. Verify a new task authenticates
and renders the index; adding the link cannot repair an already-failed pod.

After the initial tests finish and no rerun is pending, use the
[snapshot scenario rerun](https://konflux-ci.dev/docs/testing/integration/rerunning/)
for the exact candidate and verify the new run's snapshot/scenario labels. Do not
rebuild unchanged catalog content merely to rerun integration. Diagnose any new
error independently instead of assuming the credential repair fixes every failure.

### Release policy reports a missing required task

Inspect the exact failed Release's managed pipeline/policy report. The October
2026 recovery found `fbc-inject-lifecycle-oci-ta` required even for OCP 4.x, where
the approved task returned a successful no-op. Required execution evidence is
still necessary: keep clone → lifecycle task → OPM and forward the lifecycle
`SOURCE_ARTIFACT`. Update both push/PR definitions and release-management's
onboarding task-family/artifact-forwarding contract together.

Use a fresh signed build with the approved task pin, existing build account,
all supported platforms and all checks. Verify the task result, source provenance,
unchanged catalog contents and fresh completed snapshot tests before a distinct
stage retry. Do not weaken policy, spoof PaC labels, or retry the rejected image.
A successful local test or integration scenario does not prove this policy gate.

### Stage bundle has no production manifest

Check the approved Quay bundle and operand digests plus their exact mapping in
`.tekton/images-mirror-set.yaml`. Logical production pullspecs may not resolve yet
at stage; local `skopeo` does not apply cluster mirrors. QE needs the approved
mirror configuration and authorized Quay pulls. Require production pullspecs to
resolve before production release, not before stage testing.

### OPM Validation Failures

`opm validate fails` → Check bundle version mismatches; verify image accessible; run `make validate-catalogs`

### SHA Mismatch

Template SHA ≠ catalogs → Re-run `make build-catalogs`; verify no manual edits to catalog-4-*

### Commit Creation Fails

No changes staged → Verify template modified; check catalogs rebuilt

### Mirror Y-stream Conflict

`Removing unreleased bundle from Y-stream 0-XX` → Expected behavior, no action needed (see [constraints](#mirror-file-size-limit-4096-bytes))
