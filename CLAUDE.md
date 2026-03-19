# CLAUDE.md

## Which Workflow Do I Need?

**Choose based on your task:**

- **Submariner bundle released?** → [Update FBC Catalog](#update-fbc-catalog-with-new-bundle)
- **Need to sync prod URLs?** → [Update Catalog Template to Production URL](#update-catalog-template-to-production-bundle-url)
- **New OpenShift version?** → [Add Support for New OCP Version](#add-support-for-new-ocp-version)

## Quick Reference

**Version notation:**
- `0.X.Y` = Semver (e.g., 0.22.1) - used in bundle/channel names
- `0-X-Y` = Dashed (e.g., 0-22-1) - used in URLs and snapshot names
- `0-X` = Y-stream (e.g., 0-22) - used in component names

**Common commands:**
```bash
make update-bundle VERSION=0.22.1              # Most common: update with new SHA
make build-catalogs validate-catalogs          # Build and validate all catalogs
make test-scripts                               # Run fast tests (~6-7s)
```

---

## Update FBC Catalog with New Bundle

@.agents/workflows/update-catalog.md

## Update Catalog Template to Production Bundle URL

@.agents/workflows/update-prod-url.md

## Add Support for New OCP Version

@.agents/workflows/add-ocp-version.md
