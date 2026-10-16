#!/bin/bash
# Builds the dance database from the SCDDB dump and publishes it as the shared copy in the
# app's public CloudKit database. Run by the maintainer only.
#
# Usage: TEAM_ID=XXXXXXXXXX CONTAINER_ID=iCloud.your.container \
#        Scripts/publish-snapshot.sh [path/to/scddata-2.0.sql] [development|production]
#
# Needs a CloudKit management token saved with `xcrun cktool save-token`.
# Pass a local dump to avoid downloading it from the Strathspey server again.
set -euo pipefail

: "${TEAM_ID:?Set TEAM_ID}"
: "${CONTAINER_ID:?Set CONTAINER_ID}"
DUMP="${1:-}"
ENVIRONMENT="${2:-development}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [[ -z "$DUMP" ]]; then
    DUMP="$work/scddata.sql"
    curl -fsSL -o "$DUMP" "https://media.strathspey.org/scddata/scddata-2.0.sql"
fi

db="$work/snapshot.sqlite"
sqlite3 "$db" < "$DUMP"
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
