# Update FBC Catalog with New Bundle

**When:** After stage release completes, or after prod release to update bundle SHA

## Prerequisites

- Release completed in `~/konflux/submariner-release-management`
- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`

## 1. Get Bundle SHA

Extract bundle image from snapshot:

```bash
# Get snapshot name from release YAML
SNAPSHOT=$(grep "snapshot:" ~/konflux/submariner-release-management/releases/0.X/{stage,prod}/submariner-0-X-Y-*.yaml | head -1 | awk '{print $2}')

# Get bundle image (replace 0-X with version, e.g., 0-21)
oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

**Bundle registry by release type:**
- Stage: `quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-X@sha256:...`
- Prod: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:...`

## 2. Edit catalog-template.yaml

Choose your scenario:

### After Stage Release (Add New Version)

Add both channel and bundle entries for new version 0.X.Y.

**A. Add channel entry:**

Find channel (e.g., `stable-0.21`):

```bash
grep -n "name: stable-0.X" catalog-template.yaml
```

INSERT new entry at top of entries list:

```yaml
entries:
  - name: submariner.v0.X.Y          # New version
    replaces: submariner.v0.X.Z      # Previous version in channel
    skipRange: '>=0.X.0 <0.X.Y'      # Lower bound 0.X.0, upper bound this version
  - name: submariner.v0.X.Z          # Existing entry
    ...
```

**B. Add bundle entry:**

Find bundles section:

```bash
grep -n "schema: olm.bundle" catalog-template.yaml
```

INSERT new entry:

```yaml
- name: submariner.v0.X.Y            # Match channel entry
  image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-X@sha256:...  # From step 1
  schema: olm.bundle
```

### After Prod Release (Update Existing Version)

Update only bundle image SHA. No channel changes needed.

Find bundle entry:

```bash
grep -n "submariner.v0.X.Y" catalog-template.yaml
```

UPDATE image line only:

```yaml
- name: submariner.v0.X.Y            # Keep unchanged
  image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:...  # Update SHA from step 1
  schema: olm.bundle
```

### Replacing Pre-release Version (Rare)

If replacing one version with another (e.g., 0.21.1 → 0.21.2), update names in both entries:

- Channel: Change `name` and `skipRange` upper bound
- Bundle: Change `name` and `image` SHA

Build process automatically renames generated files.

## 3. Build, Validate, Commit

```bash
cd ~/konflux/submariner-operator-fbc

# Generate catalogs (4-16 through 4-20)
make build-catalogs

# Validate
make validate-catalogs

# Commit
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle v0.X.Y"
git push origin main
```

Build automatically updates component SHAs in relatedImages based on bundle image.

## 4. Verify FBC Snapshots

After push, Konflux builds new snapshots (~15-30 min). Verify all tests pass:

```bash
for VERSION in 16 17 18 19 20; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant --sort-by=.metadata.creationTimestamp | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

All must show `TestPassed`.

## Done When

- `catalog-template.yaml` updated
- Catalogs rebuilt and validated
- Changes committed and pushed
- All 5 FBC snapshots (4-16 through 4-20) show TestPassed
- Snapshot names recorded for next step (create FBC release)
