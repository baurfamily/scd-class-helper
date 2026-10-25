#!/bin/bash
# Builds the dance database from the SCDDB dump and publishes it as the shared copy in the
# app's public CloudKit database. Run by the maintainer only.
#
# Usage: TEAM_ID=XXXXXXXXXX CONTAINER_ID=iCloud.your.container \
#        Scripts/publish-snapshot.sh [path/to/scddata-2.0.sql] [development|production]
#        (the environment can also be the only argument, e.g. Scripts/publish-snapshot.sh production)
#
# Needs a CloudKit *user* token (writing records acts as you) saved with `xcrun cktool save-token`.
# Importing the schema (`cktool import-schema`) uses a management token instead.
# Pass a local dump to avoid downloading it from the Strathspey server again.
set -euo pipefail

: "${TEAM_ID:?Set TEAM_ID}"
: "${CONTAINER_ID:?Set CONTAINER_ID}"
DUMP="${1:-}"
ENVIRONMENT="${2:-development}"
# Allow the environment alone as the only argument (no local dump).
if [[ "$DUMP" == "development" || "$DUMP" == "production" ]]; then
    ENVIRONMENT="$DUMP"
    DUMP=""
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [[ -z "$DUMP" ]]; then
    DUMP="$work/scddata.sql"
    curl -fsSL -o "$DUMP" "https://media.strathspey.org/scddata/scddata-2.0.sql"
fi

db="$work/snapshot.sqlite"
# The dump runs "-- START METADATA" into the inserts on one line; split it so they aren't commented out.
perl -pe 's/-- START METADATA/-- START METADATA\n/' "$DUMP" | sqlite3 "$db"
sqlite3 "$db" "CREATE INDEX IF NOT EXISTS dance_ucname ON dance(ucname);"

version="$(sqlite3 "$db" "SELECT value FROM metadata WHERE key = 'dump_version';")"
dances="$(sqlite3 "$db" "SELECT COUNT(*) FROM dance;")"
[[ -n "$version" && "$dances" -gt 1000 ]] || { echo "Database looks wrong (version='$version', dances=$dances)" >&2; exit 1; }

echo "Publishing version $version ($dances dances) to $CONTAINER_ID ($ENVIRONMENT)"
xcrun cktool create-record \
    --team-id "$TEAM_ID" --container-id "$CONTAINER_ID" \
    --environment "$ENVIRONMENT" --database-type public \
    --record-type DatabaseSnapshot \
    --fields-json "{\"version\":{\"type\":\"stringType\",\"value\":\"$version\"},\"danceCount\":{\"type\":\"int64Type\",\"value\":$dances},\"file\":{\"type\":\"assetType\",\"value\":\"FILE\"}}" \
    --asset-files "FILE=$db"
echo "Done. Clients use the newest version; delete old records in the CloudKit dashboard when convenient."
