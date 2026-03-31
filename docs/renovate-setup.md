# Renovate Auto-Merge Configuration

## Overview

This repository uses Renovate (via Konflux's MintMaker service) to automatically manage dependency updates with selective auto-merge for low-risk changes.

## What Gets Auto-Merged

### 1. Tekton Task SHA Updates (Weekly)
- **Files:** All `.tekton/*.yaml` pipeline files
- **Changes:** SHA256 digest updates for Tekton task bundles
- **Schedule:** Saturday (aligns with Konflux bot schedule)
- **Safety:** Requires all 6 CI checks to pass before merge

**Example:** `task-init:0.4@sha256:OLD_SHA` → `@sha256:NEW_SHA`

### 2. OPM Version Updates (Minor/Patch Only)
- **File:** `catalog.Dockerfile`
- **Changes:** Minor or patch version bumps (e.g., v1.65.0 → v1.65.1 or v1.66.0)
- **Blocked:** Major version updates (e.g., v1.x → v2.x) require manual review
- **Safety:** Requires all 6 CI checks to pass before merge

**Example:** `ARG OPM_IMAGE=quay.io/operator-framework/opm:v1.65.0` → `:v1.66.0`

## What Requires Manual Review

- **OPM major version updates** (v1.x → v2.x) - Breaking changes possible
- **Any failing CI checks** - Auto-merge is blocked until all tests pass

## Required CI Checks

All auto-merge PRs must pass these 6 checks:

1. **Tests** (`make test`) - Unit & integration tests
2. **Test Image** - Container image build and validation
3. **Validate Catalogs** - OPM validation for all OCP versions
4. **Markdown Lint** - Documentation quality
5. **Shellcheck** - Shell script quality
6. **YAML Lint** - YAML file quality

## Safety Features

### Branch Protection (Recommended Setup)

Enable in GitHub repository settings:

1. **Require status checks to pass before merging**
   - Select all 6 workflow checks
2. **Require branches to be up to date**
   - Prevents stale PR merges
3. **Optional: Enable merge queue**
   - Batches PRs, prevents conflicts

### Auto-Merge Configuration

- **`automerge: true`** - Enable auto-merge
- **`automergeType: "pr"`** - Use GitHub PR interface (respects branch protection)
- **`platformAutomerge: true`** - Use GitHub's native auto-merge
- **`ignoreTests: false`** - **Critical:** Wait for CI checks to pass

## Configuration Details

### Renovate Settings

```json
{
  "dependencyDashboard": false,  // Reduce noise
  "prConcurrentLimit": 10,        // Limit open PRs
  "schedule": ["on saturday"]     // Tekton updates on Saturday
}
```

### Custom Managers

**OPM Version Tracking:**
- Custom regex manager extracts version from `ARG OPM_IMAGE=...` line
- Tracks versions from Docker Hub/Quay.io
- Uses semantic versioning (major.minor.patch)

## How It Works

### Normal Flow (Auto-Merge)

1. **Saturday:** Renovate creates PR with Tekton SHA updates
2. **Automatically:** GitHub Actions runs all 6 CI checks
3. **~5-15 min:** CI checks complete
4. **If all pass:** GitHub auto-merges the PR
5. **If any fail:** PR stays open, requires manual intervention

### Manual Review Flow (OPM Major)

1. Renovate creates PR for OPM v2.0.0
2. CI checks run automatically
3. Even if passing, auto-merge is **disabled**
4. Developer reviews changes
5. Manual merge: `gh pr merge --squash`

## Monitoring Auto-Merge

### Check Auto-Merge Status

```bash
# List open Renovate PRs
gh pr list --author "app/red-hat-konflux-kflux-prd-rh02"

# Check if auto-merge is enabled on a PR
gh pr view <PR_NUMBER> --json autoMergeRequest

# Check CI status
gh pr checks <PR_NUMBER>
```

### Disable Auto-Merge Temporarily

If you need to pause auto-merge:

```bash
# On a specific PR
gh pr ready --undo <PR_NUMBER>

# Or edit renovate.json and set automerge: false
```

## Troubleshooting

### Auto-Merge Not Happening

**Check:**
1. All 6 CI checks passed?
2. Branch protection rules configured?
3. PR is in "ready" state (not draft)?
4. No merge conflicts?

**Debug:**
```bash
gh pr view <PR_NUMBER> --json statusCheckRollup
```

### CI Checks Failing

**Common causes:**
- Test failures (check `make test` output)
- Linting errors (run `make lint` locally)
- Catalog validation issues (run `make validate-catalogs`)

**Fix:**
1. Close the bot PR
2. Fix issues locally
3. Wait for bot to recreate PR (or create manual PR)

### Too Many Bot PRs

**Adjust schedule:**
```json
{
  "schedule": ["on the first day of the month"]  // Monthly instead of weekly
}
```

## Security Considerations

### Verified Bot Commits

All Renovate commits are signed by:
- **GitHub App:** `red-hat-konflux-kflux-prd-rh02[bot]`
- **GPG Key:** `B5690EEEBB952194`

**Always verify** the PR author before merging.

### CVE/Security Updates

- MintMaker marks security updates with `[SECURITY]` in PR title
- Security PRs bypass schedule restrictions
- Consider adding CVE auto-merge preset if needed:

```json
{
  "extends": ["github>konflux-ci/mintmaker-presets:cve-automerge-critical"]
}
```

## Migration from Manual Merges

### Before Renovate

Manual process (5-10 min per PR):
1. Bot creates PR
2. Developer runs `gh pr checks`
3. Waits for CI (~5-15 min)
4. Manually runs `gh pr merge --squash`

### After Renovate

Automated (0 developer time for passing PRs):
1. Bot creates PR on Saturday
2. CI runs automatically
3. **Auto-merge** when all checks pass
4. Developer only intervenes if CI fails

**Time savings:** ~5-10 min per week on routine updates

## Customization

### Add More Auto-Merge Rules

Example: Auto-merge GitHub Actions updates:

```json
{
  "matchManagers": ["github-actions"],
  "automerge": true,
  "schedule": ["on sunday"]
}
```

### Disable Auto-Merge

To disable auto-merge completely:

```json
{
  "automerge": false
}
```

Or per package:

```json
{
  "matchPackageNames": ["quay.io/operator-framework/opm"],
  "automerge": false
}
```

## References

- [Renovate Documentation](https://docs.renovatebot.com/)
- [MintMaker User Guide](https://konflux-ci.dev/docs/mintmaker/user/)
- [Konflux Build Definitions renovate.json](https://github.com/konflux-ci/build-definitions/blob/main/renovate.json) - Comprehensive example
- [GitHub Merge Queues](https://konflux-ci.dev/docs/patterns/github-merge-queues/)

## Support

For issues with Renovate/MintMaker:
- Tag `@mintmaker-team` in Slack
- Create issue in https://github.com/konflux-ci/mintmaker

For repository-specific issues:
- Create issue in https://github.com/stolostron/submariner-operator-fbc/issues
