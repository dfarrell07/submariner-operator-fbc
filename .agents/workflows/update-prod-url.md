# Update Catalog Template to Production Bundle URL

**When:** After prod release completes (not immediately urgent, but before quay.io URLs expire)

**Why:** Bundle images are initially added with temporary quay.io workspace URLs. After production release, these should be updated to permanent registry.redhat.io URLs in the template source to match the generated catalogs.

**Do you need this workflow?**

The `update-bundle.sh` script **automatically converts released bundles** from quay.io → registry.redhat.io when you run `make update-bundle`. After running that command, check your template:

```bash
grep -c "quay.io" catalog-template.yaml  # Should return 0 if all converted
```

**You need this manual workflow only if:**
- Running `grep "quay.io" catalog-template.yaml` shows quay.io URLs still present
- You're working with bundles added before the auto-conversion feature (pre-0.22.x)
- The automated conversion failed for some bundles

**Context:** The `render-catalog.sh` script auto-converts quay.io URLs to registry.redhat.io during catalog builds (lines 171-186), and `update-bundle.sh` does the same via `audit_bundle_urls()` and `convert_released_bundles()` functions. This manual workflow is a fallback for edge cases.

---

## Manual Workflow

### Prerequisites

**Release State:**
- Prod release completed in submariner-release-management
- Bundle already in catalog-template.yaml with quay.io URL

**Required Tools:**
- `curl`, `jq`, `yq`, `grep`, `awk`, `sed` (text processing)
- `gh` (GitHub CLI, authenticated)
- `make`, `git` (repository management)

## 1. Get Production Bundle URL and SHA

```bash
# For version 0.22.1
VERSION=0.22.1
MINOR=${VERSION%.*}  # e.g., 0.22
Y_STREAM=${MINOR#*.}  # e.g., 22 (for bundle naming)

# Get prod bundle URL from release files (from official stolostron repository)
# Note: GitHub raw URLs don't support wildcards (*). You need the exact filename.
# List files in the directory first to find the exact timestamp/hash in the filename.
REPO=https://raw.githubusercontent.com/stolostron/submariner-release-management
# Example: Replace * with actual timestamp from GitHub web UI or API
# PROD_URL=$(curl -s \
#   $REPO/refs/heads/main/releases/${MINOR}/prod/submariner-${VERSION//./-}-TIMESTAMP.yaml \
#   | grep "bundleImage:" | head -1 | awk '{print $2}')
echo "ERROR: This workflow needs updating - curl with wildcards doesn't work"
exit 1

if [[ -z "$PROD_URL" ]]; then
  echo "✗ ERROR: Could not find production bundle URL in release files"
  echo "  Checked: $REPO/refs/heads/main/releases/${MINOR}/prod/submariner-${VERSION//./-}-*.yaml"
  exit 1
fi

echo "Production bundle URL:"
echo "  $PROD_URL"

# Extract SHA from URL
PROD_SHA=${PROD_URL##*@sha256:}
echo "Production SHA: $PROD_SHA"

# Get current URL in catalog-template
CURRENT_URL=$(grep -A 1 "submariner.v${VERSION}" catalog-template.yaml \
  | grep "image:" | awk '{print $2}')

if [[ -z "$CURRENT_URL" ]]; then
  echo "✗ ERROR: Could not find bundle submariner.v${VERSION} in catalog-template.yaml"
  exit 1
fi

echo "Current template URL:"
echo "  $CURRENT_URL"

# Verify SHA matches
CURRENT_SHA=${CURRENT_URL##*@sha256:}
if [[ "$CURRENT_SHA" == "$PROD_SHA" ]]; then
  echo "✓ SHAs match - safe to update URL"
else
  echo "✗ ERROR: SHAs don't match!"
  echo "  Current: $CURRENT_SHA"
  echo "  Prod:    $PROD_SHA"
  exit 1
fi
```

## 2. Update catalog-template.yaml

Update the bundle image URL:

```bash
# FROM (quay.io pre-release URL):
image: quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-22@sha256:abc123...

# TO (registry.redhat.io production URL with same SHA):
image: registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:abc123...
```

**Manual edit:**

```bash
vi catalog-template.yaml
# Find the bundle entry for the version
# Update the image URL to registry.redhat.io (keep same SHA)
```

**Or scripted:**

```bash
# Replace quay URL with registry.redhat.io URL (keeping SHA)
sed -i "s|quay.io/redhat-user-workloads/submariner-tenant/submariner-bundle-0-${Y_STREAM}@sha256:${PROD_SHA}|registry.redhat.io/rhacm2/submariner-operator-bundle@sha256:${PROD_SHA}|g" catalog-template.yaml
```

## 3. Build, Validate, and Test Catalogs

Build, validate, and test catalogs (~2-5 min):

```bash
cd ~/konflux/submariner-operator-fbc
make build-catalogs validate-catalogs test-scripts
```

**Expected changes** (`git status --short`):

```text
M  catalog-template.yaml
M  catalog-4-14/bundles/bundle-v${VERSION}.yaml
M  catalog-4-15/bundles/bundle-v${VERSION}.yaml
M  catalog-4-16/bundles/bundle-v${VERSION}.yaml
M  catalog-4-17/bundles/bundle-v${VERSION}.yaml
M  catalog-4-18/bundles/bundle-v${VERSION}.yaml
M  catalog-4-19/bundles/bundle-v${VERSION}.yaml
M  catalog-4-20/bundles/bundle-v${VERSION}.yaml
M  catalog-4-21/bundles/bundle-v${VERSION}.yaml
```

**Note:** Expected 9 changes = 1 template + 8 catalog directories (4-14 through 4-21).
File paths shown above are bundle files within each catalog directory.

**IMPORTANT:** Catalog bundles should have **NO substantive changes**:

- `catalog-template.yaml` - URL changes quay.io → registry.redhat.io (**source** change)
- `catalog-4-*/bundles/bundle-v${VERSION}.yaml` - **ONLY** formatting/reordering (**output** unchanged)

**Why no URL changes in built catalogs?** The build script auto-converts quay.io → registry.redhat.io
(`scripts/render-catalog.sh:171-186`). By updating the template now, the build becomes a no-op, preventing future
failures when quay.io URLs expire.

Verify minimal changes:

- `git diff` shows only formatting/reordering (no URL changes in built catalogs)
- Each bundle file: `2 insertions(+), 2 deletions(-)` - bundle image moved in relatedImages list:

  ```diff
   relatedImages:
  -  - image: registry.redhat.io/.../submariner-operator-bundle@sha256:...
     - image: registry.redhat.io/.../lighthouse-agent-rhel9@sha256:...
     ...
  +  - image: registry.redhat.io/.../submariner-operator-bundle@sha256:...
  ```

- If you see URL changes or content differences, stop and investigate.

## 4. Create PR

**Reminder:** If in a new shell, re-run Step 1 to define `VERSION`, `PROD_SHA`, and other variables needed below.

Create branch and commit:

```bash
# Branch naming: <major>.<minor>-prod-url (example for 0.22.1: 22.1-prod-url)
git checkout -b 22.1-prod-url
git add catalog-template.yaml catalog-4-*/
git commit -s -m "Update catalog template to prod bundle URL for v0.22.1" \
  -m "Changes quay.io pre-release URL to registry.redhat.io production URL." \
  -m "Same SHA digest, prevents quay.io expiration."
git push origin 22.1-prod-url
```

Create pull request:

```bash
gh pr create --title "Update catalog template to prod bundle URL for v${VERSION}" \
  --body "Changes quay.io pre-release URL to registry.redhat.io production URL.

Same SHA digest (\`${PROD_SHA:0:12}...\`), prevents future build failures from quay.io expiration.

Not immediately time-sensitive, but must be completed before quay.io URLs expire."
```

## 5. Verify and Merge

Wait for CI checks (~5-15 min):

```bash
gh pr checks
```

All checks should pass (FBC builds for 4-14 through 4-21).

Merge when passing:

```bash
gh pr merge --squash
```

## Notes

- **Must be completed eventually** - builds will fail once quay.io URLs expire
- Not immediately time-critical - quay.io URLs have retention period after prod release
- Can be batched with other catalog updates before expiration
- Only applies to current Konflux workflow - early bundles (0.17.x, 0.18.x) were added directly with
  registry.redhat.io URLs before Konflux and don't need this step

## Troubleshooting

### Bundle not found in production

**Error:** `Could not find production bundle URL in release files`

**Solutions:**

- Verify prod release completed in submariner-release-management
- Check REPO variable points to correct GitHub repo/branch
- Confirm VERSION matches an actual released version

### SHAs don't match

**Error:** `SHAs don't match! Current: ... Prod: ...`

**Solutions:**

- Verify you're updating the correct bundle version
- Check that template hasn't been manually edited with wrong SHA
- Confirm production release matches the bundle in template

### sed command doesn't match any URLs

**Error:** Template unchanged after sed command (Step 2)

**Solutions:**

- Verify Y_STREAM extraction is correct (should be "21" for version 0.21.2)
- Check template actually contains quay.io URLs (not already converted)
- Run `grep quay.io catalog-template.yaml` to verify URLs exist

## See Also

- [Update FBC Catalog with New Bundle](update-catalog.md) - Main workflow for adding/updating bundles
  (this workflow typically follows that one)
