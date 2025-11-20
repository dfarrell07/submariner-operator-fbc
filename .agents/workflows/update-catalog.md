# Update FBC Catalog with New Bundle

**When:** After stage release completes, or after prod release to update bundle SHA

## Prerequisites

- Release completed in `~/konflux/submariner-release-management`
- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`

## Process

### 1. Get Bundle SHA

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

### 2. Edit catalog-template.yaml

Manual editing required (`make add-bundle` doesn't work).

**A. Update channel entry (stable-0.X):**

Find your channel:

```bash
grep -n "name: stable-0.X" catalog-template.yaml
```

**If version doesn't exist yet** (first stage release of 0.X.Y), INSERT new entry at top of entries list:

```yaml
entries:
  - name: submariner.v0.X.Y          # New version
    replaces: submariner.v0.X.Z      # Previous version in channel
    skipRange: '>=0.X.0 <0.X.Y'      # Update upper bound
  - name: submariner.v0.X.Z          # Existing previous version
    ...
```

**If version already exists** (updating existing 0.X.Y), UPDATE skipRange if needed:

```yaml
entries:
  - name: submariner.v0.X.Y          # Existing version
    replaces: submariner.v0.X.Z
    skipRange: '>=0.X.0 <0.X.Y'      # Verify upper bound matches
```

**B. Update bundle entry:**

Find bundles section:

```bash
grep -n "schema: olm.bundle" catalog-template.yaml
```

**If version doesn't exist yet**, INSERT new entry:

```yaml
- name: submariner.v0.X.Y            # Match channel entry
  image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-X@sha256:...  # From step 1
  schema: olm.bundle
```

**If version already exists**, UPDATE image SHA only:

```yaml
- name: submariner.v0.X.Y            # Keep existing name
  image: NEW_REGISTRY/submariner-bundle@sha256:NEW_SHA  # Update from step 1
  schema: olm.bundle
```

### 3. Build, Validate, Commit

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

### 4. Verify FBC Snapshots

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

- `catalog-template.yaml` updated with correct bundle SHA
- Catalogs rebuilt and validated
- Changes committed and pushed
- All 5 FBC snapshots (4-16 through 4-20) show TestPassed
- Snapshot names recorded for next step (create FBC release)
