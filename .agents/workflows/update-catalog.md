# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

- Stage or prod release completed in `~/konflux/submariner-release-management`
- Bundle image published to registry.redhat.io or registry.stage.redhat.io
- Know the bundle SHA from the completed release

## Process

### 1. Get Bundle Image Reference

After release completes, get bundle SHA from snapshot:

```bash
# For stage release
SNAPSHOT=$(grep "snapshot:" ~/konflux/submariner-release-management/releases/0.X/stage/submariner-0-X-Y-stage-*.yaml | awk '{print $2}')

# Get bundle component image
oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
# Example output: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:faf527c733c1...
```

**Bundle image registry by release type:**
- **Stage**: `quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-X@sha256:XXXXX`
- **Prod**: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:XXXXX`

Note: For prod, the bundle SHA comes from the stage registry initially, then gets updated to prod registry after prod release completes.

### 2. Update catalog-template.yaml

Manual editing required (`make add-bundle` doesn't work). Edit two sections:

**A. Channel entry** (around line 81-90 for stable-0.21):

```yaml
entries:
  - name: submariner.v0.21.2          # Update version
    replaces: submariner.v0.21.0      # Previous version in channel
    skipRange: '>=0.20.0 <0.21.2'     # Update upper bound
```

**B. Bundle entry** (around line 149-152):

```yaml
- name: submariner.v0.21.2            # Match channel entry name
  image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:faf527c733c1...  # From step 1
  schema: olm.bundle
```

**Notes:**
- Use stage registry for initial catalog update (after stage release)
- Update to prod registry after prod release completes (just change bundle image SHA, keep same name)
- Component SHAs in relatedImages are updated automatically by `make build-catalogs` based on bundle image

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

## Replacing Pre-release Versions

If replacing a pre-release (e.g., 0.21.1 → 0.21.2), update both sections with new version and SHA:

- Channel entry: Update `name` and `skipRange` upper bound
- Bundle entry: Update `name` and `image` SHA
- Run `make build-catalogs` - this automatically renames generated bundle files

## Updating Stage to Prod

After prod release completes, update only the bundle image SHA in catalog-template.yaml:

```yaml
# Change from:
image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:OLD_SHA

# To:
image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:NEW_SHA
```

Run `make build-catalogs` again - relatedImages automatically update to prod SHAs.

## References

- FBC repo README: `~/konflux/submariner-operator-fbc/README.md`
- Catalog template: `~/konflux/submariner-operator-fbc/catalog-template.yaml`
- Example bundle: `~/konflux/submariner-operator-fbc/catalog-4-20/bundles/bundle-v0.21.2.yaml`
