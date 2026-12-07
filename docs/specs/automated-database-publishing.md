# Automated Database Snapshot Publishing

## Goal

Let the maintainer refresh the shared dance database with one terminal command.

Running the refresh downloads the current Strathspey dump, builds and validates a
local SQLite snapshot, publishes it to the public production CloudKit database,
and prunes old snapshots while retaining one version for rollback.

This is a maintainer workflow, not an in-app feature. Publishing requires an
Apple Developer account and CloudKit authorization and must not be available to
normal app users.

## User experience

From the repository root, the normal production workflow is:

```sh
Scripts/publish-snapshot.sh
```

The command defaults to the production environment and requires no arguments or
team/container environment variables for this repository.

The command reports concise progress for:

1. Preflight checks.
2. Downloading the Strathspey SQL dump.
3. Building the SQLite snapshot.
4. Validating the snapshot.
5. Publishing the snapshot to CloudKit.
6. Verifying the published snapshot.
7. Removing superseded records.
8. Final success and retention status.

On success, the output includes the published version, dance count, publication
count, environment, container, and which CloudKit snapshot versions remain.

Errors stop the command, identify the failed phase, and preserve the last known
good CloudKit state whenever the failure occurs before a new snapshot has been
verified.

## Configuration and authorization

- The script discovers the development team ID and CloudKit container ID from
  the checked-in Xcode project and entitlements.
- A maintainer can override discovery with environment variables when necessary
  for testing another team or container.
- A CloudKit user token is saved in the macOS Keychain with
  `xcrun cktool save-token --type user`. Because user tokens are short-lived,
  the maintainer must refresh it when the script reports that it has expired.
- A CloudKit management token is saved with
  `xcrun cktool save-token --type management` for schema checks and deployment.
- The script never writes, prints, requests, or commits the token.
- Missing tools, project metadata, schema, network access, or authorization
  produce actionable preflight or operation errors.
- The existing explicit development-environment workflow remains available for
  maintainer testing.

## Refresh workflow

### 1. Preflight

Before downloading or deleting data, verify:

- Xcode's `cktool` and the required command-line tools are available.
- The repository project and entitlements provide one team ID and one CloudKit
  container ID.
- A valid user token can query the selected public CloudKit database.
- If the `DatabaseSnapshot` record type is absent from the development
  environment, deploy the checked-in schema before querying records.
- If the record type is absent from production, report that production schema
  deployment must be performed once in CloudKit Console and stop without
  changing snapshot records. Apple does not expose a production schema
  deployment endpoint through `cktool`.
- The temporary working directory can be created.

### 2. Download and build

- Download a fresh dump from
  `https://media.strathspey.org/scddata/scddata-2.0.sql`.
- Build the snapshot in a temporary directory, not in a shared or persistent
  location.
- Normalize the dump metadata marker exactly as the existing publisher does.
- Apply the existing database indexes needed by the app.
- Remove temporary files after completion or failure.

An optional local dump argument remains supported for repeatable debugging, but
the zero-argument command always downloads a fresh copy.

### 3. Validate

Reject the snapshot before publishing if:

- SQLite reports that the database is malformed.
- Required application tables or metadata are absent.
- The dump version is not a valid `yyyyMMdd` value.
- The dance count is implausibly low.
- The publication count or RSCDS publication count cannot be read.
- The expected schema or database file validation used by the app fails.

The script prints the resulting validation counts so unexpected but technically
valid content is visible before the command proceeds to CloudKit.

### 4. Publish

- Check CloudKit for an already-published record with the same validated dump
  version. If one is already readable with a file asset, reuse it instead of
  uploading another copy.
- Otherwise, publish one `DatabaseSnapshot` record into the public database for
  the selected environment.
- Store the snapshot version, dance count, and SQLite file asset consistently
  with the current CloudKit schema and the app's `SharedSnapshot` reader.
- A rerun of the same dump version must not publish an additional record.
- Publication failure must not trigger record deletion.

### 5. Verify

After publishing:

- Query CloudKit and confirm that a record with the published version and dance
  count is readable.
- Confirm the record has a file asset.
- Treat the publication as active only after this verification succeeds.

### 6. Retain and prune

Keep:

1. One verified record for the newly published version.
2. One record for the immediately previous distinct valid version, if one
   exists.

Delete:

- All duplicate records for either retained version.
- Every record older than the retained previous version.
- Records with invalid version values that are not needed by the app.

Retention is based on distinct CloudKit dump versions, newest first, not record
creation time. Version ordering must match the app's existing
newest-version-first behavior.

Deletion starts only after the new record has been published and verified.
Deletion failures produce a nonzero exit after reporting the retained and
remaining records; they do not invalidate the newly published copy.

## Failure and rollback behavior

- Network, build, or validation failure leaves CloudKit unchanged.
- Publish failure leaves the prior newest and rollback snapshots in place.
- Post-publish verification failure leaves CloudKit records in place for manual
  inspection and does not begin deletion.
- Cleanup failure must be safe to rerun.
- Keeping the previous distinct version allows rollback by deleting the newer
  CloudKit record. The script does not silently roll back or republish on its own.
- A rerun converges CloudKit toward the same two-version state instead of
  accumulating duplicates.

## Compatibility

- Do not change the app's `DatabaseSnapshot` record type or field names.
- Do not change how the app selects the newest shared snapshot.
- Keep support for explicitly publishing to the development environment.
- Keep the existing optional local-dump argument for troubleshooting.
- Update the maintainer documentation and remove the requirement to supply
  `TEAM_ID` and `CONTAINER_ID` for the normal production refresh.

## Acceptance scenarios

1. From the repository root, running `Scripts/publish-snapshot.sh` with no
   arguments completes a production refresh using project-discovered IDs.
2. A valid Strathspey dump is converted, indexed, and validated before CloudKit
   is modified.
3. A malformed dump, missing metadata, or implausibly small database exits
   nonzero and creates no CloudKit record.
4. Loss of network or CloudKit authorization reports the failed phase without
   deleting any existing snapshot.
5. A successful refresh publishes and verifies a new snapshot before deleting
   any old record.
6. After cleanup, CloudKit contains exactly the newest published version and one
   previous distinct version when both exist.
7. Duplicate records for retained versions are removed.
8. Rerunning the same input is idempotent and leaves at most two distinct
   versions.
9. A cleanup failure can be retried without republishing additional duplicate
   records.
10. The development environment and local-dump debugging paths continue to
    work.
11. Tokens and other credentials never appear in source, command output, or
    generated files.
