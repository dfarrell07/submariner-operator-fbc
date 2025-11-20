# Update FBC Catalog with New Bundle

**When:** After stage release completes, or after prod release to update bundle SHA

## Prerequisites

- Release completed in `~/konflux/submariner-release-management`
- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`

## After Stage Release (Add New Bundle)

### 1. Get Bundle SHA

```bash
# Extract snapshot name from release YAML
SNAPSHOT=$(grep "snapshot:" ~/konflux/submariner-release-management/releases/0.X/stage/submariner-0-X-Y-stage-*.yaml | head -1 | awk '{print $2}')

# Get bundle image (replace 0-X with version, e.g., 0-21)
oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

Example output: `quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-21@sha256:faf527c733c1...`

### 2. Edit catalog-template.yaml

Manual editing required (`make add-bundle` doesn't work).

**Find and update channel entry:**

```bash
# Search for your version's channel
grep -n "name: stable-0.X" catalog-template.yaml
```

Update the entries list:

```yaml
entries:
  - name: submariner.v0.X.Y          # New version
    replaces: submariner.v0.X.Z      # Previous version in channel
    skipRange: '>=0.X.0 <0.X.Y'      # Update upper bound
```

**Add bundle entry:**

```bash
# Find where to add (look for other v0.X bundles)
grep -n "submariner.v0.X" catalog-template.yaml
```

Add new entry:

```yaml
- name: submariner.v0.X.Y            # Match channel entry name
  image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-X@sha256:XXXXX  # From step 1
  schema: olm.bundle
```

### 3. Build, Validate, Commit

```bash
cd ~/konflux/submariner-operator-fbc

# Generate catalogs for all OCP versions (4-16 through 4-20)
make build-catalogs

# Validate
make validate-catalogs

# Commit
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Add bundle v0.X.Y to catalog"
git push origin main
```

Build process automatically:
- Generates catalog-4-XX/ directories from template
- Updates component SHAs in relatedImages based on bundle image
- Replaces dev URLs with prod URLs

### 4. Verify FBC Snapshots

After push, Konflux builds new FBC snapshots (~15-30 min):

```bash
# Monitor snapshots
oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp | grep "^submariner-fbc"

# Check tests pass for each OCP version (4-16 through 4-20)
for VERSION in 16 17 18 19 20; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

All must show `TestPassed`.

## After Prod Release (Update Bundle SHA)

After prod release completes, update catalog to use prod registry:

### 1. Get Prod Bundle SHA

```bash
# Extract snapshot from prod release YAML
SNAPSHOT=$(grep "snapshot:" ~/konflux/submariner-release-management/releases/0.X/prod/submariner-0-X-Y-prod-*.yaml | head -1 | awk '{print $2}')

# Get prod bundle image
oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

Example output: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:ab91bcd9cf...`

### 2. Update Bundle SHA Only

In `catalog-template.yaml`, find the bundle entry and update only the image SHA:

```bash
# Find the bundle
grep -n "submariner.v0.X.Y" catalog-template.yaml
```

Change:

```yaml
- name: submariner.v0.X.Y
  image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:NEW_SHA  # Update SHA only
  schema: olm.bundle
```

### 3. Rebuild and Commit

```bash
# Rebuild catalogs (component SHAs automatically update to prod)
make build-catalogs
make validate-catalogs

git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update bundle v0.X.Y to prod SHA"
git push origin main
```

Verify FBC snapshots as in step 4 above.

## Special Case: Replace Pre-release Version

If replacing an existing version (e.g., 0.21.1 → 0.21.2):

1. Update both channel entry (name, skipRange) and bundle entry (name, image SHA)
2. Run `make build-catalogs` - generated files automatically rename

## Done When

- `catalog-template.yaml` updated
- Catalogs rebuilt and validated
- Changes committed and pushed
- All 5 FBC snapshots (4-16 through 4-20) show TestPassed
- Snapshot names recorded for next step (create FBC release)
