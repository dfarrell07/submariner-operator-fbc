# Edge Case Validation Analysis - scripts/

Analysis of missing edge case validation that could cause real failures.

## Critical Issues

### 1. **render-catalog.sh: Unvalidated yq output before critical operations**

**Location**: `render-catalog.sh:122, 125-126`

**Missing validation**: `schema` variable from yq is used without checking if extraction succeeded.

```bash
schema=$(yq eval '.schema' "${doc_file}")

if [[ "${schema}" == "olm.bundle" ]]; then
    bundle_version=$(yq eval '.properties[] | select(.type == "olm.package").value.version' "${doc_file}")
    bundle_release=$(yq eval '.properties[] | select(.type == "olm.package").value.release' "${doc_file}")
```

**Scenario**: If yq fails or doc_file has no `.schema` field, `schema` is empty/null. The if-elif chain silently skips the file (line 144: `rm "${doc_file}"`), losing catalog data.

**Impact**: Silent data loss if catalog format changes or yq fails.

**Fix needed**: Check if `schema` is empty before conditionals:
```bash
schema=$(yq eval '.schema' "${doc_file}")
if [ -z "$schema" ] || [ "$schema" = "null" ]; then
    echo "ERROR: Could not extract schema from ${doc_file}"
    exit 1
fi
```

---

### 2. **render-catalog.sh: Bundle version extraction without validation**

**Location**: `render-catalog.sh:125-131`

**Missing validation**: `bundle_version` can be empty if properties array doesn't contain `olm.package` type.

```bash
bundle_version=$(yq eval '.properties[] | select(.type == "olm.package").value.version' "${doc_file}")
bundle_release=$(yq eval '.properties[] | select(.type == "olm.package").value.release' "${doc_file}")
# If there's a release field, append it to the version
if [[ "${bundle_release}" != "null" && -n "${bundle_release}" ]]; then
    bundle_version="${bundle_version}+${bundle_release}"
fi
bundle_file="${catalog_dir}/bundles/bundle-v${bundle_version}.yaml"
mv "${doc_file}" "${bundle_file}"
```

**Scenario**: If bundle has malformed properties (no `olm.package` type), `bundle_version` is empty. Line 131 creates file `bundle-v.yaml` (invalid name).

**Impact**: Malformed bundle files that break catalog validation.

**Fix needed**:
```bash
if [ -z "$bundle_version" ] || [ "$bundle_version" = "null" ]; then
    echo "ERROR: Could not extract version from bundle ${doc_file}"
    exit 1
fi
```

---

### 3. **generate-catalog-template.sh: Missing array check before loop**

**Location**: `generate-catalog-template.sh:47-55`

**Missing validation**: No check if `yq` returns valid data before loop.

```bash
for entry in $(CHANNEL="$channel" yq -r '.entries[] | select(.schema == "olm.channel" and .name == env(CHANNEL)).entries[].name' "catalog-template-${ocp_version//./-}.yaml"); do
    version=${entry#*\.v}
    if shouldPrune "${ocp_version}" "${version}"; then
        # ... prune logic
    fi
done
```

**Scenario**: If channel has `entries: null` or `entries: []`, yq returns empty string. Loop doesn't execute but `version` extraction (line 49: `${entry#*\.v}`) silently produces empty string if entry format is unexpected.

**Impact**: Loop might skip validation if yq fails silently.

**Fix needed**: Validate yq output format or check version is non-empty before operations:
```bash
for entry in $(CHANNEL="$channel" yq -r '...'); do
    [ -z "$entry" ] && continue
    version=${entry#*\.v}
    if [ -z "$version" ]; then
        echo "ERROR: Could not extract version from entry: $entry"
        exit 1
    fi
    # ... rest of logic
done
```

---

### 4. **fetch-catalog-containerized.sh: Missing directory existence check**

**Location**: `fetch-catalog-containerized.sh:46-47`

**Missing validation**: `CATALOG_DIR` existence not verified before cat operation.

```bash
CATALOG_DIR="${EXTRACTED_CATALOG_PATH}/configs/${package}"
(cat "${CATALOG_DIR}/package.json" "${CATALOG_DIR}"/channels/*.json "${CATALOG_DIR}"/bundles/*.json) | \
```

**Scenario**: If `${package}` directory doesn't exist in extracted catalog (package not in index, typo in name), cat fails with cryptic error.

**Impact**: Unhelpful error message; user doesn't know if extraction failed or package doesn't exist.

**Fix needed**:
```bash
if [ ! -d "$CATALOG_DIR" ]; then
    echo "ERROR: Package '${package}' not found in catalog at ${CATALOG_DIR}"
    echo "Available packages:"
    ls -1 "${EXTRACTED_CATALOG_PATH}/configs/" 2>/dev/null || echo "(none)"
    exit 1
fi
```

---

### 5. **update-bundle.sh: Division by zero risk in verify_catalogs**

**Location**: `update-bundle.sh:882-885`

**Missing validation**: If no catalogs are found (glob doesn't match), `VERIFIED=0` and check passes incorrectly.

```bash
if [ $VERIFIED -eq 0 ]; then
    echo "✗ WARNING: No catalogs were verified (all skipped)"
    return 1
fi
```

**Scenario**: If `catalog-*/` glob finds 0 directories (all deleted accidentally), loop never runs, `VERIFIED=0`, function returns 1 (correct behavior). However, if all files are skipped (line 843), same state occurs but represents different failure mode.

**Impact**: LOW - Already handled correctly, but distinction between "no catalogs exist" vs "all skipped" unclear.

**Fix needed**: Add pre-check for catalog existence:
```bash
# Before loop at line 832
CATALOG_DIRS=(catalog-*/)
if [ ${#CATALOG_DIRS[@]} -eq 0 ] || [ ! -d "${CATALOG_DIRS[0]}" ]; then
    echo "✗ ERROR: No catalog directories found (catalog-*/ missing)"
    return 1
fi
```

---

### 6. **update-bundle.sh: Network timeout without fallback**

**Location**: `update-bundle.sh:541-544`

**Missing validation**: `timeout` command exit code 124 is handled (line 551), but no retry logic for transient network failures.

```bash
local exit_code=0
timeout 30 skopeo inspect "docker://$prod_image" >/dev/null 2>&1 || exit_code=$?

if [ $exit_code -eq 0 ]; then
    # released
elif [ $exit_code -eq 124 ]; then
    echo "⚠️  $name: TIMEOUT checking registry.redhat.io (network issue?)"
    # Don't add to UNRELEASED_BUNDLES - timeout is indeterminate
```

**Scenario**: Transient network hiccup (1-2 seconds) causes timeout. Bundle skipped from conversion even though it might be released.

**Impact**: Requires manual re-run to catch bundles that timed out.

**Fix needed**: Retry with exponential backoff (similar to render-catalog.sh lines 11-39):
```bash
local max_attempts=3
local attempt=1
while [ $attempt -le $max_attempts ]; do
    timeout 30 skopeo inspect "docker://$prod_image" >/dev/null 2>&1 && exit_code=0 && break
    exit_code=$?
    if [ $exit_code -eq 124 ] && [ $attempt -lt $max_attempts ]; then
        echo "⚠️  Timeout attempt $attempt/$max_attempts, retrying..."
        sleep $((2 ** attempt))
    fi
    attempt=$((attempt + 1))
done
```

---

## Medium-Priority Issues

### 7. **update-bundle.sh: Empty QUAY_BUNDLES iteration**

**Location**: `update-bundle.sh:523-559`

**Missing validation**: While loop reads from `QUAY_BUNDLES` but doesn't validate each line is valid JSON before parsing.

```bash
while IFS= read -r bundle; do
    [ -z "$bundle" ] && continue  # GOOD: empty line check
    local name
    local image
    name=$(echo "$bundle" | jq -r '.name')
    image=$(echo "$bundle" | jq -r '.image')
```

**Scenario**: If yq returns malformed JSON (partial line, corrupted data), jq fails with error. Script exits due to `set -e`.

**Impact**: Entire update-bundle run fails instead of gracefully skipping bad entry.

**Fix needed**: Validate JSON before parsing:
```bash
while IFS= read -r bundle; do
    [ -z "$bundle" ] && continue
    if ! echo "$bundle" | jq empty 2>/dev/null; then
        echo "⚠️  WARNING: Malformed JSON in bundle entry, skipping: $bundle"
        continue
    fi
    # ... rest of parsing
done
```

---

### 8. **render-catalog.sh: csplit failure handling**

**Location**: `render-catalog.sh:112`

**Missing validation**: `csplit` can fail if file has no YAML document separators (`---`).

```bash
csplit -s -f "${catalog_dir}/doc" "${catalog_file}" /---/ "{*}"
```

**Scenario**: If catalog file is single-document YAML (no `---` separators), csplit fails silently (`-s` suppresses messages). No doc files created, loop at 114 doesn't execute, catalog directory is empty.

**Impact**: Empty catalog directory passes through to validation, causing cryptic opm failures.

**Fix needed**: Check csplit exit code and validate output:
```bash
if ! csplit -s -f "${catalog_dir}/doc" "${catalog_file}" /---/ "{*}"; then
    echo "ERROR: Failed to split catalog file ${catalog_file}"
    exit 1
fi

# Verify at least one doc file was created
if ! ls "${catalog_dir}"/doc* >/dev/null 2>&1; then
    echo "ERROR: No documents found in ${catalog_file} (missing --- separators?)"
    exit 1
fi
```

---

### 9. **generate-catalog-template.sh: shouldPrune version comparison edge case**

**Location**: `generate-catalog-template.sh:20-26`

**Missing validation**: `sort --version-sort` can behave unexpectedly with non-standard version strings.

```bash
shouldPrune() {
  oldest_version="$(jq -r ".[\"${1}\"]" drop-versions.json).99"

  [[ "$(printf "%s\n%s\n" "${2}" "${oldest_version}" | sort --version-sort | tail -1)" == "${oldest_version}" ]]

  return $?
}
```

**Scenario**: If `${2}` (version from channel) contains unexpected format (e.g., `"null"`, `""`, or malformed version), sort comparison gives incorrect result.

**Impact**: Bundles incorrectly pruned or kept, breaking upgrade paths.

**Fix needed**: Validate version format before comparison:
```bash
shouldPrune() {
  local ocp_version="$1"
  local check_version="$2"

  if [ -z "$check_version" ] || [ "$check_version" = "null" ]; then
      echo "ERROR: Invalid version for pruning check: '$check_version'"
      return 1
  fi

  oldest_version="$(jq -r ".[\"${ocp_version}\"]" drop-versions.json).99"

  if [ -z "$oldest_version" ] || [ "$oldest_version" = "null.99" ]; then
      echo "ERROR: OCP version ${ocp_version} not found in drop-versions.json"
      return 1
  fi

  [[ "$(printf "%s\n%s\n" "${check_version}" "${oldest_version}" | sort --version-sort | tail -1)" == "${oldest_version}" ]]
}
```

---

### 10. **image-extract.sh: Missing podman create validation**

**Location**: `image-extract.sh:46`

**Missing validation**: `podman create` can fail if image doesn't exist or requires auth.

```bash
CONTAINER_ID=$(podman create "$IMAGE_ID")
```

**Scenario**: If image doesn't exist locally and pull fails (no registry auth, network down), `CONTAINER_ID` is empty. Line 49 trap tries to remove empty container ID, causing confusing error.

**Impact**: Misleading error message from trap instead of helpful "image not found" message.

**Fix needed**:
```bash
CONTAINER_ID=$(podman create "$IMAGE_ID" 2>&1) || {
    echo "❌ Error: Failed to create container from image '$IMAGE_ID'"
    echo "    Ensure image exists and you have necessary credentials."
    exit 1
}

if [ -z "$CONTAINER_ID" ]; then
    echo "❌ Error: podman create returned empty container ID"
    exit 1
fi
```

---

## Low-Priority Issues (Defensive Programming)

### 11. **format-yaml.sh: No validation of find output**

**Location**: `format-yaml.sh:14`

**Missing validation**: `find` piped to `while read` - if find fails (permission denied), loop silently continues.

**Scenario**: If directory permissions prevent reading some YAML files, they're skipped without warning.

**Impact**: LOW - Incomplete formatting, but doesn't break functionality.

**Fix needed**: Check find exit code after loop:
```bash
find ... | while read ...; done
if [ ${PIPESTATUS[0]} -ne 0 ]; then
    echo "WARNING: find command encountered errors"
fi
```

---

### 12. **update-bundle.sh: Missing validation of git operations**

**Location**: `update-bundle.sh:978-989`

**Missing validation**: `git add` and `git diff` operations don't verify repository state.

```bash
if ! git add catalog-template.yaml catalog-*/ 2>/dev/null; then
    echo "✗ ERROR: Failed to stage catalog files"
    return 1
fi
```

**Scenario**: If user runs script outside git repository or in detached HEAD state, git commands fail unexpectedly.

**Impact**: MEDIUM - Script should validate git repo exists before commit operations.

**Fix needed**: Add pre-check in main():
```bash
# After cd "$REPO_ROOT" at line 1017
if ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo "ERROR: Not in a git repository"
    exit 1
fi
```

---

## Summary

**Critical (6)**: Issues that cause silent data loss, incorrect catalog generation, or cryptic failures
**Medium (4)**: Issues that cause unhelpful errors or require manual intervention
**Low (2)**: Defensive programming improvements

**Highest priority fixes**:
1. render-catalog.sh schema validation (line 122) - prevents silent data loss
2. render-catalog.sh bundle version validation (line 125) - prevents malformed bundles
3. fetch-catalog-containerized.sh directory check (line 46) - improves error messaging
4. update-bundle.sh git repo validation - prevents confusing failures outside git repos
