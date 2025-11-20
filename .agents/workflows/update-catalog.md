# Update FBC Catalog with New Bundle

**When:** After stage or prod release completes

## Prerequisites

- Cluster access: `oc login --web https://api.kflux-prd-rh02.0fk9.p1.openshiftapps.com:6443/`
- Disconnect from RH VPN (blocks registry.redhat.io access)

## 1. Get Bundle Image

```bash
# Example for 0.21.2: replace 0.X → 0.21, 0-X-Y → 0-21-2, 0-X → 0-21
REPO=https://raw.githubusercontent.com/dfarrell07/submariner-release-management
SNAPSHOT=$(curl -s \
  $REPO/refs/heads/main/releases/0.X/stage/submariner-0-X-Y-*.yaml \
  | grep "snapshot:" | head -1 | awk '{print $2}')
oc get snapshot $SNAPSHOT -n submariner-tenant \
  -o jsonpath='{.spec.components[?(@.name=="submariner-bundle-0-X")].containerImage}'
```

## 2. Edit catalog-template.yaml

### Scenario A: New patch (add 0.21.2 after 0.21.1)

Add channel entry as first entry in `stable-0.X` channel:

```yaml
      - name: submariner.v0.X.Y
        replaces: submariner.v0.X.Z
        skipRange: '>=0.X.0 <0.X.Y'
```

Add bundle as last entry before `schema: olm.template.basic`:

```yaml
  - name: submariner.v0.X.Y
    image: <bundle-image-from-step-1>
    schema: olm.bundle
```

### Scenario B: Update SHA

Update `image` in existing bundle (for prod release or re-release):

```yaml
    image: <bundle-image-from-step-1>
```

### Scenario C: Replace version

Skip problematic version, release next version in its place.

Update channel and bundle (build renames files automatically):

- Channel: `name` (v0.21.1 → v0.21.2), `skipRange` (<0.21.1 → <0.21.2)
- Bundle: `name` (v0.21.1 → v0.21.2), `image`

## 3. Build, Validate, Commit

Build and validate catalogs (~2-5 min):

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs validate-catalogs
```

Verify expected file changes:

```bash
git status --short
# Scenario A (new version): 14 files (7 bundles + 7 channels)
# Scenario B (update SHA): 7 files (7 bundles only)
# Scenario C (replace version): variable
```

Commit template and generated catalogs:

```bash
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog with bundle v0.X.Y"
git push origin main
```

## 4. Verify Snapshots

Wait for Konflux (~15-30 min after push), then verify all OCP versions:

```bash
for VERSION in 14 15 16 17 18 19 20; do
  SNAPSHOT=$(oc get snapshots -n submariner-tenant \
    --sort-by=.metadata.creationTimestamp \
    | grep "^submariner-fbc-4-$VERSION" | tail -1 | awk '{print $1}')
  echo "=== 4-$VERSION: $SNAPSHOT ==="
  oc get snapshot $SNAPSHOT -n submariner-tenant \
    -o jsonpath='{.metadata.annotations.test\.appstudio\.openshift\.io/status}' \
    | jq -r '.[] | "\(.scenario): \(.status)"'
done
```

All tests must show `TestPassed`.

Record snapshot names (`submariner-fbc-4-XX-xxxxx`) for FBC release.

## Done When

- Catalogs pushed
- All 7 snapshots (4-14 through 4-20) show `TestPassed`
- Snapshot names recorded
