# OCP 5.0 FBC pipeline readiness

The catalog/tooling change in #81 is merged. This PR adds the 5-0 push/PR
pipelines and lifecycle artifact forwarding. It does not activate OCP 5 in the
default release scope or establish operator installation/compatibility.

## Remaining gates

1. Reconcile the reviewed release-data tenant resources: Application, Component,
   build ServiceAccount, integration scenarios and stage/prod release configuration.
   The October 12 read still returned no 5-0 Component or build ServiceAccount.
   Current GitLab main/MRs remain inaccessible; refresh the cached configuration
   draft before submitting it. Do not provision from guessed profiles or credentials.
2. Verify integration registry access and the resolved install pipeline/profile.
   The shared runner's credential mount link fixed the 4.x production-index 401s;
   retain it in tenant configuration. That proves access recovery, not a 5.0 install.
3. Refresh task trust and run the exact Konflux build after configuration sync.
   The recorded lifecycle pin expires October 31, 2026; FIPS, OPM and validate pins
   expire October 30. A trusted digest is not necessarily non-expiring or free of
   deny rules. Preserve all checks and all four platforms.
4. Validate the signed merged-source snapshot, lifecycle output and actual
   platform catalogs, then exercise the intended operator bundle on an actual
   OCP 5 cluster. Record the channel, CSV, cluster version and completed install/QE
   results. PR scenarios or push tests that skip installation do not qualify support.
5. Publish only through the existing reviewed release procedure, using the exact
   QE-approved snapshot. Activate 5-0 in the default scope only after those gates.

Release-management [#117](https://github.com/stolostron/submariner-release-management/pull/117)
adds the lifecycle task family and parameter/artifact forwarding to the onboarding
contract. Older checkouts reject this pipeline; use the reviewed contract update
without removing a required task or weakening policy.

Keep the lifecycle repair for existing 4.x pipelines separately reviewable.
Submariner 0.23.4 remains scoped to active applicable OCP 4.16–4.21; all six were
stage-released October 12. Neither 4.22 nor 5.0 contains that release's bundle.

Use the recovery workflow from FBC #85 and the release-management stage/QE
workflows for completed evidence and exact identities. This PR drops its older
snapshot-loop edit so it cannot conflict with or restore superseded guidance.
