# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

Before running any workflow (automated or manual):

1. **Cluster Access:** Login to Konflux cluster for snapshot detection

   ```bash
   oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/
   ```

   **Note:** Read-only access is sufficient for the automated workflow.

2. **Network:** Disconnect from RH VPN (it blocks registry.redhat.io access)

3. **Repository:** Run from repository root

   ```bash
   cd ~/konflux/submariner-operator-fbc
   ```

4. **Release Complete:** Ensure the Submariner bundle release completed in
   submariner-release-management (stage or prod) before updating the FBC.

## Automated Workflow (Recommended)

For most use cases, use the automated script:

```bash
# UPDATE: Rebuild existing version with new SHA (most common)
# Use when: Konflux rebuilt the bundle with same version but new image SHA
make update-bundle VERSION=0.21.2

# ADD: Add new Y-stream version
# Use when: First release of a new minor version (0.22.0, 0.23.0, etc.)
make update-bundle VERSION=0.22.0

# REPLACE: Skip broken version in upgrade path
# Use when: Version 0.21.1 has critical bug, release 0.21.2 to replace it
make update-bundle VERSION=0.21.2 REPLACE=0.21.1

# AUTO_CONVERT: Convert quay.io URLs to registry.redhat.io
# Use when: Production release completed, update template URLs
make update-bundle VERSION=0.21.2 AUTO_CONVERT=true

# SNAPSHOT: Use specific snapshot (bypass auto-detection)
# Use when: Auto-detection fails or you need a specific build
make update-bundle VERSION=0.21.2 SNAPSHOT=submariner-0-21-xxxxx
```

**What the script does automatically:**

1. Finds latest passing snapshot from Konflux (or uses `SNAPSHOT=` parameter)
2. Detects scenario (UPDATE/ADD/REPLACE) based on catalog state
3. Updates `catalog-template.yaml` with bundle and channel entries
4. Rebuilds all 8 OCP catalogs (4.14-4.21)
5. Runs `opm validate` on all catalogs
6. Formats YAML files
7. Creates signed commit with scenario metadata

**After the script completes successfully:**

Continue to [Step 4: Verify CI and Merge](#4-verify-ci-and-merge) for:

- Pushing changes
- Creating pull request
- Waiting for CI validation
- Merging when tests pass
- Post-merge Konflux snapshot verification

---

## Manual Workflow (Special Cases Only)

Use this manual workflow only if you need to handle edge cases or troubleshoot the automation.

### Manual Prerequisites

Same as automated workflow (see above): cluster access and VPN disconnect.

## 1. Get Bundle Image and Snapshot

```bash
# For version 0.21.2, replace: 0.X → 0.21, 0-X-Y → 0-21-2, 0-X → 0-21
# Change /stage/ to /prod/ if updating from prod release
# NOTE: Replace 'dfarrell07' with your GitHub username or use 'stolostron' for official repo
REPO=https://raw.githubusercontent.com/dfarrell07/submariner-release-management
SNAPSHOT=$(curl -s \
  $REPO/refs/heads/main/releases/0.X/stage/submariner-0-X-Y-*.yaml \
  | grep "snapshot:" | head -1 | awk '{print $2}')
echo "Snapshot: $SNAPSHOT"
oc get snapshot $SNAPSHOT -n submariner-tenant \
  -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

Copy snapshot name above for commit message in Step 3.

## 2. Edit catalog-template.yaml

### Scenario A: Add new version

Add as first entry in `stable-0.X` channel:

```yaml
      - name: submariner.v0.X.Y
        replaces: submariner.v0.X.Z
        skipRange: '>=0.X.0 <0.X.Y'
```

Add as last entry before `schema: olm.template.basic`:

```yaml
  - name: submariner.v0.X.Y
    image: <bundle-image-from-step-1>
    schema: olm.bundle
```

### Scenario B: Update SHA

Update `image` in existing bundle:

```yaml
    image: <bundle-image-from-step-1>
```

### Scenario C: Replace version

Skip problematic version by releasing next version in its place.

Update channel entry `name` and `skipRange`:

```yaml
      - name: submariner.v0.21.2        # was v0.21.1
        replaces: submariner.v0.21.0
        skipRange: '>=0.21.0 <0.21.2'   # was <0.21.1
```

Update bundle `name` and `image`:

```yaml
  - name: submariner.v0.21.2            # was v0.21.1
    image: <bundle-image-from-step-1>
    schema: olm.bundle
```

**Note:** Build automatically renames catalog files to match new version.

## 3. Build, Validate, Create PR

Build, validate, and test catalogs (~2-5 min):

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs validate-catalogs test-scripts
```

Verify expected file changes (`git status --short`):

- Scenario A (ADD): ~17 files (8 bundles + 8 channels + template)
- Scenario B (UPDATE): ~9 files (8 bundles + template)
- Scenario C (REPLACE): Variable (depends on affected catalogs)

Note: File count may vary if older OCP versions prune the bundle.

Create branch and commit:

```bash
# Branch: X.Y-stage or X.Y-prod (example: 21.2-stage)
git checkout -b X.Y-stage
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle v0.X.Y stage" -m "Snapshot: submariner-0-X-xxxxx"
git push origin X.Y-stage
```

Create pull request:

```bash
gh pr create --title "Update catalog with bundle v0.X.Y stage" \
  --body "Snapshot: submariner-0-X-xxxxx"
```

## 4. Verify CI and Merge

Wait for CI checks to complete (~5-15 min), then verify:

```bash
gh pr checks
```

CI tests FBC builds for OCP versions 4-14 through 4-21 with multiple
scenarios (operator, standard). All checks must pass.

Merge when passing:

```bash
gh pr merge --squash
```

## 5. Verify Konflux Snapshots

Wait for Konflux builds (~15-30 min after merge).

Verify OCP versions show `TestPassed`:

```bash
for VERSION in 14 15 16 17 18 19 20 21; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant \
    --sort-by=.metadata.creationTimestamp \
    | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant \
    -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' \
    | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

All scenarios should show `TestPassed`. The snapshot names from the output above will be
needed when creating the FBC release in submariner-release-management.

## Follow-up: Update to Production Bundle URL

After a prod release completes, update catalog-template.yaml from temporary
quay.io URLs to permanent registry.redhat.io URLs. This must be done before
quay.io URLs expire to prevent build failures. See:

- [Update Catalog Template to Production Bundle URL](update-prod-url.md)

Not time-critical immediately after release, but required eventually.

## Troubleshooting

### Snapshot not found

**Error:** `No push-event snapshot found for version X.Y`

**Solutions:**

- Verify the release completed in submariner-release-management
- Check you're logged into the correct Konflux cluster
- Provide explicit snapshot: `make update-bundle VERSION=X.Y.Z SNAPSHOT=submariner-X-Y-xxxxx`

### Network/Registry Access Issues

**Error:** `Failed to access registry.redhat.io`

**Solutions:**

- Disconnect from RH VPN (it blocks registry.redhat.io)
- Check network connectivity
- Verify you're not behind a firewall blocking registry access

### OPM Validation Failures

**Error:** `opm validate` fails on generated catalogs

**Solutions:**

- Check for bundle version mismatches (see README TODOs)
- Verify bundle image is accessible
- Run `make validate-catalogs` to see specific errors
- Check catalog-template.yaml for syntax errors

### SHA Mismatch

**Error:** Template SHA doesn't match catalogs

**Solutions:**

- Ensure you ran `make build-catalogs` after template changes
- Check that `scripts/render-catalog.sh` completed successfully
- Verify no manual edits to generated catalog-4-* files

### Commit Creation Fails

**Error:** Cannot create commit (no changes staged)

**Solutions:**

- Verify template was actually modified
- Check that catalogs were rebuilt
- Ensure you're in the repository root
- Run `git status` to see actual changes
