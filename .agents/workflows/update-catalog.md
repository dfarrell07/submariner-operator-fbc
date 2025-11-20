# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

- Stage or prod release completed in `~/konflux/submariner-release-management`
- Bundle image published to registry.redhat.io or registry.stage.redhat.io
- Know the bundle SHA from the completed release

## Process

### 1. Get Bundle Image Reference

From the completed release in submariner-release-management repo:

```bash
# Find the release YAML (stage or prod)
ls ~/konflux/submariner-release-management/releases/0.X/{stage,prod}/*.yaml

# Get the bundle SHA from registry (after release completes)
# TODO: Add command to extract bundle SHA from release pipeline output
```

**Bundle image format:**
- Stage: `registry.stage.redhat.io/rhacm2/submariner-operator-bundle@sha256:XXXXX`
- Prod: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:XXXXX`

### 2. Update catalog-template.yaml

**TODO:** Document the process of editing `catalog-template.yaml` to add/update bundle.

Current understanding from README:
- `catalog-template.yaml` is the source of truth
- `make add-bundle BUNDLE_IMAGE=...` should work but doesn't
- Manual editing required

Key fields to update:
- Bundle image reference with SHA
- Bundle version (e.g., `v0.21.2`)
- Related images with component SHAs

### 3. Build Catalogs

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs
```

This generates catalog-4-XX/ directories (4-16 through 4-20) from the template.

### 4. Validate Catalogs

```bash
make validate-catalogs
```

### 5. Commit and Push

```bash
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle for 0.X.Y"
git push origin main
```

### 6. Wait for FBC Snapshots

After push, Konflux automatically builds new FBC snapshots for each OCP version.

Monitor in submariner-tenant namespace:

```bash
# Check for new snapshots (takes ~15-30 minutes)
oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp | grep "^submariner-fbc"
```

### 7. Verify Snapshot Tests

For each OCP version (4-16 through 4-20):

```bash
SNAPSHOT=$(oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp | grep "^submariner-fbc-4-XX" | tail -1 | awk '{print $1}')

# Both tests must pass
oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' | jq -r '.[] | "\(.scenario): \(.status)"'
```

## Done When

- `catalog-template.yaml` updated with new bundle SHA
- Catalogs rebuilt and validated
- Changes committed and pushed
- All 5 FBC snapshots (4-16 through 4-20) show TestPassed for both tests
- Snapshot names recorded for next step (create FBC release)

## Common Issues

**TODO:** Document common issues and fixes:
- Bundle version mismatches
- Component SHA mismatches
- Channel naming issues (alpha vs stable)
- Validation failures

## References

- FBC repo README: `~/konflux/submariner-operator-fbc/README.md`
- Catalog template: `~/konflux/submariner-operator-fbc/catalog-template.yaml`
- Example bundle: `~/konflux/submariner-operator-fbc/catalog-4-20/bundles/bundle-v0.21.2.yaml`
