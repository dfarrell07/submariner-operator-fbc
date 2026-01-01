# Add Support for New OCP Version

**When:** Red Hat releases new OCP version and ACM announces support

**Prerequisites:** konflux-release-data MR for new OCP version must be merged first. This triggers the
Konflux bot to automatically create a PR in this repo with `.tekton/` pipeline files for the new component.

## Setup

**Note:** Run Setup and all steps in the same shell session (variables are not persisted).

```bash
cd ~/konflux/submariner-operator-fbc
git fetch origin

# Set versions (edit these)
NEW=4-21               # New OCP version (hyphenated)
NEW_DOT=4.21           # New OCP version (dotted)
MIN_SUB=0.22           # Minimum Submariner version for this OCP
```

## 1. Checkout Bot's PR Branch

After konflux-release-data MR merges, the Konflux bot creates a PR with `.tekton/` files for the new
component. The bot's PR is incomplete (missing `build-args`) - we'll fix it before merging.

```bash
# Check for bot PR (may take a few minutes after konflux-release-data merge)
gh pr list --search "submariner-fbc-${NEW}"

# Get the bot's branch name and checkout
BOT_BRANCH="konflux-submariner-fbc-${NEW}"
git checkout "$BOT_BRANCH"
git log --oneline -2  # Should show bot's commit on top
```

**Note:** If the bot PR doesn't appear after ~10 minutes, check that the konflux-release-data MR was
merged and ArgoCD has synced the new Application/Component resources.

## 2. Update drop-versions.json

Add entry mapping OCP version to minimum Submariner version:

```bash
# View current entries
cat drop-versions.json

# Add new entry (insert before closing brace)
# Example: "4.21": "0.22"
```

Edit `drop-versions.json` to add the new OCP version entry.

## 3. Build Catalogs

Generate catalog directory for the new OCP version:

```bash
make build-catalogs

# Verify new catalog was created
ls -d catalog-${NEW}/ || { echo "ERROR: catalog-${NEW} not created"; exit 1; }
echo "✓ catalog-${NEW} created"
```

**Note:** This step requires network access to registry.redhat.io. If network unavailable, copy from
previous catalog (e.g., `catalog-4-20`) and include only bundles >= MIN_SUB version.

## 4. Fix Tekton Build Args

The bot's `.tekton/` files are missing required `build-args`. Add this block after `value: catalog.Dockerfile`
and before `pipelineSpec:` in both files:

```yaml
  - name: build-args
    value:
    - INPUT_DIR=catalog-${NEW}
    - OPM_IMAGE=registry.redhat.io/openshift4/ose-operator-registry-rhel9:v${NEW_DOT}
```

Edit both files:

```bash
# Reference working file for exact placement
grep -B2 -A6 "dockerfile" .tekton/submariner-fbc-4-20-push.yaml | head -10

# Edit both files - add build-args block after "value: catalog.Dockerfile" line
vim .tekton/submariner-fbc-${NEW}-push.yaml
vim .tekton/submariner-fbc-${NEW}-pull-request.yaml

# Verify
grep -A4 "build-args" .tekton/submariner-fbc-${NEW}-push.yaml
```

**Why:** The bot creates basic `.tekton/` files but doesn't know which catalog directory to build or
which OPM version to use. Without these args, the build fails with "missing INPUT_DIR build argument".

## 5. Update extract-all-catalogs.sh

Update the version range in `scripts/extract-all-catalogs.sh`:

```bash
NEW_NUM=${NEW#4-}  # Extract number: 4-21 → 21
PREV_NUM=$((NEW_NUM - 1))

# Update range
sed -i "s/{16\.\.${PREV_NUM}}/{16..${NEW_NUM}}/" scripts/extract-all-catalogs.sh

# Verify
grep "for i in" scripts/extract-all-catalogs.sh
```

## 6. Validate and Commit

```bash
make validate-catalogs

# Commit fix ON TOP of bot's commit
git add drop-versions.json catalog-${NEW}/ .tekton/submariner-fbc-${NEW}-*.yaml scripts/extract-all-catalogs.sh
git commit -s -m "Fix ${NEW_DOT} FBC: add build-args, catalog, and drop-versions entry

- Add INPUT_DIR=catalog-${NEW} and OPM_IMAGE build-args (critical)
- Generate and commit catalog-${NEW}/ directory
- Add \"${NEW_DOT}\": \"${MIN_SUB}\" to drop-versions.json
- Update extract-all-catalogs.sh to include ${NEW_DOT}"

# Push to bot's branch (updates the PR)
git push origin "$BOT_BRANCH"
```

Verify: `git log --oneline -2` shows your fix commit on top of bot's commit.

## 7. Merge the Fixed PR

Wait for CI to pass, then merge:

```bash
gh pr view  # Check status
gh pr merge --squash  # Merge when ready
```

## 8. Update Workflow Docs (this repo)

Update OCP version references in workflow files:

**`.agents/workflows/update-catalog.md`:**

- Version range: `"4-16 through 4-20"` → include new version
- Version loop: `for VERSION in 16 17 18 19 20` → add new version number

**`.agents/workflows/update-prod-url.md`:**

- Expected files list: `M  catalog-4-20/bundles/...` block → add new catalog line
- Catalog count: `"7 catalogs (4-14 through 4-20)"` → update count and range
- Version range: `"4-16 through 4-20"` → include new version

Commit as separate PR or include with other changes.

## Done When

- PR merged (bot's tekton + your fix commit)
- Catalog on main: `gh api repos/stolostron/submariner-operator-fbc/contents/catalog-${NEW} --jq '.name'`
- Snapshots building: `oc get snapshots -n submariner-tenant | grep "submariner-fbc-${NEW}"`
- Workflow docs updated

**Next:** Update submariner-release-management release workflow version loops.
