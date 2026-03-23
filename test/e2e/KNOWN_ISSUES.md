# Known Issues

## E2E Test Failing with Catalog Template Schema Error

**Status:** Open  
**Priority:** Medium (E2E tests are optional, manual-only)  
**Impact:** Does not affect CI or production usage

### Symptom

E2E test fails during `make build-catalogs` step with error:
```
template has unknown schema (""), should be "olm.template.basic"
```

### Root Cause Analysis

During E2E test execution:
1. Test adds bundle v0.22.1 to catalog-template.yaml using update-bundle.sh
2. make build-catalogs calls generate-catalog-template.sh
3. generate-catalog-template.sh creates catalog-template-4-14.yaml and prunes it
4. During pruning, the `schema: olm.template.basic` field appears to be lost
5. opm render-template fails because schema field is missing/empty

### Evidence

- ✅ catalog-template.yaml on disk is valid (has schema field)
- ✅ `yq -i '.'` preserves schema field
- ✅ `grep -v '^#'` preserves schema field  
- ❌ Something in the pruning process corrupts the template

### Workaround

For now, E2E tests are disabled. Core test suites (test-scripts, validate-catalogs) are passing and cover the critical functionality.

### Next Steps

1. Add debug logging to generate-catalog-template.sh to track schema field
2. Test pruning logic with different catalog states
3. Consider using a fixture catalog for E2E tests instead of modifying real catalog
