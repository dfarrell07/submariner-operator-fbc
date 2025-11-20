# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

- Release completed in `~/konflux/submariner-release-management`
- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`

## 1. Get Bundle SHA

```bash
# Extract bundle image from snapshot (replace 0-X with version, e.g., 0-21)
RELEASE_DIR=~/konflux/submariner-release-management/releases
SNAPSHOT=$(grep "snapshot:" \
  $RELEASE_DIR/0.X/{stage,prod}/submariner-0-X-Y-*.yaml \
  | head -1 | awk '{print $2}')
oc get snapshot $SNAPSHOT -n submariner-tenant \
  -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

Output:

- Stage: `quay.io/redhat-user-workloads/.../submariner-bundle-0-X@sha256:...`
- Prod: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:...`

## 2. Edit catalog-template.yaml

### Scenario A: Add New Version (First stage release)

Add channel entry at top of `stable-0.X` entries list:

```yaml
entries:
  - name: submariner.v0.X.Y
    replaces: submariner.v0.X.Z
    skipRange: '>=0.X.0 <0.X.Y'
  - name: submariner.v0.X.Z
    ...
```

Add bundle entry in bundles section:

```yaml
- name: submariner.v0.X.Y
  image: <bundle-image-from-step-1>
  schema: olm.bundle
```

### Scenario B: Update Bundle SHA (Prod release or re-release)

Find existing bundle entry and update only the `image` line:

```yaml
  image: <bundle-image-from-step-1>
```

### Scenario C: Replace Version (Rare, e.g., 0.21.1 → 0.21.2)

Update both channel and bundle entries:

- Channel entry: `name` (v0.21.1 → v0.21.2) and `skipRange` upper bound
- Bundle entry: `name` (v0.21.1 → v0.21.2) and `image` SHA

Build renames generated catalog files automatically.

## 3. Build, Validate, Commit

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs validate-catalogs
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle v0.X.Y"
git push origin main
```

Build updates relatedImages component SHAs from bundle.

## 4. Verify Snapshots

After push, Konflux builds new snapshots (~15-30 min). Verify all OCP versions:

```bash
for VERSION in 16 17 18 19 20; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant \
    --sort-by=.metadata.creationTimestamp \
    | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant \
    -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' \
    | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

All tests must show `TestPassed`. Record snapshot names for next step.

## Done When

- Template updated, catalogs built/validated, changes pushed
- All 5 FBC snapshots (4-16 through 4-20) show TestPassed
- Snapshot names recorded for FBC release step
