# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

- Release completed in `~/konflux/submariner-release-management`
- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`

## 1. Get Bundle Image

```bash
# Replace 0-X with version (e.g., 0-21)
RELEASE_DIR=~/konflux/submariner-release-management/releases
SNAPSHOT=$(grep "snapshot:" \
  $RELEASE_DIR/0.X/{stage,prod}/submariner-0-X-Y-*.yaml \
  | head -1 | awk '{print $2}')
oc get snapshot $SNAPSHOT -n submariner-tenant \
  -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

Returns bundle image with digest:

- Stage: `quay.io/redhat-user-workloads/.../submariner-bundle-0-X@sha256:...`
- Prod: `registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:...`

## 2. Edit catalog-template.yaml

### Scenario A: New patch (e.g., add 0.21.2 when 0.21.1 exists)

Add channel entry at top of `stable-0.X` channel's entries:

```yaml
      - name: submariner.v0.X.Y
        replaces: submariner.v0.X.Z
        skipRange: '>=0.X.0 <0.X.Y'
```

Add bundle entry at end of file:

```yaml
  - name: submariner.v0.X.Y
    image: <bundle-image-from-step-1>
    schema: olm.bundle
```

### Scenario B: Update SHA (prod release or re-release)

Find existing bundle entry and update only `image`:

```yaml
    image: <bundle-image-from-step-1>
```

### Scenario C: Replace version (rare, e.g., 0.21.1 → 0.21.2 pre-release)

In channel entry: change `name` (v0.21.1 → v0.21.2) and `skipRange` (<0.21.1 → <0.21.2)

In bundle entry: change `name` (v0.21.1 → v0.21.2) and `image`

Build renames bundle files (bundle-v0.21.1.yaml → bundle-v0.21.2.yaml) automatically.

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

Wait for Konflux to build snapshots (~15-30 min), then verify all OCP versions:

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

All tests must show `TestPassed`; record snapshot names for FBC release.

## Done When

- Template updated, catalogs built/validated, changes pushed
- All 5 snapshots (4-16 through 4-20) show TestPassed
- Snapshot names recorded for FBC release
