# OCP 5.0 FBC onboarding: execution handoff

Reviewed October 12, 2026. The current execution plans live in
[release-management PR #111](https://github.com/stolostron/submariner-release-management/pull/111):

- [Existing 4.x failure recovery](https://github.com/stolostron/submariner-release-management/blob/ab2e40779b5c29b7770cd5edfc5b3932e94420f9/plans/fbc-failure-recovery.md).
- [OCP 5.0 rollout](https://github.com/stolostron/submariner-release-management/blob/ab2e40779b5c29b7770cd5edfc5b3932e94420f9/plans/ocp-5-0-fbc-rollout.md).

These immutable links identify the reviewed published plans. PR #111 remains open;
later local verification must be reviewed and published before replacing these pins.
The [earlier investigation](https://github.com/stolostron/submariner-operator-fbc/blob/1e8b3c26137b49db60a0d93853f144990770f304/plans/ocp-5-0-fbc-onboarding.md)
remains historical evidence.

PR #82 still fails at `init` because `build-pipeline-submariner-fbc-5-0` is missing.
Reconcile its Application, Component and ImageRepository first, then verify the
generated account and credential bindings and rerun the exact PR head.
The separate stage/prod admission change is a later release prerequisite.
Current GitLab main and live Konflux resources still require authenticated checks.

The 4.x registry repair links the existing Red Hat registry secret to the
integration runner. Validate the secret, field ownership and task credential
initialization, then rerun the verified original snapshots. A build retest does
not rerun a selected snapshot's integration tests.

Before using scripted OCP 5 build verification, add reviewed lifecycle-task support
to `scripts/fbc-onboard.py` in release-management. Its current task-family check
rejects #82's `fbc-inject-lifecycle` task. Preserve artifact forwarding, ordering
and all existing build checks; do not delete injection to satisfy the verifier.
Also require completed aggregate snapshot tests and validate the expected injected
content. Read the task's `TEST_OUTPUT` and lifecycle records: a successful TaskRun
alone does not prove that injection succeeded.

The twelve PR task refs remain allowlisted at the October 12 read, but five expire
October 30/31 or November 6. Recheck trust, deny rules and exact-head EC before
execution. Expiry is separate from the demonstrated missing-account failure.

Neither released bundles in 4.x indexes nor an aggregate ITS pass proves 5.0 index
membership or installation. Check the actual selected bundle/channel and resolved
tasks, confirm cluster-profile access before provisioning, and retain installation
and QE evidence on an observed 5.0.x cluster. Keep the deprecated EaaS path and 4.x
channel coverage out of this immediate repair. Production must reuse the exact
QE-approved stage snapshot and verify publication before activating default 5.0 scope.
