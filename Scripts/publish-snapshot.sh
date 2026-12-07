#!/bin/bash
# Downloads and validates the latest SCDDB dump, then publishes and prunes shared
# DatabaseSnapshot records in the app's public CloudKit database.
#
# Usage:
#   Scripts/publish-snapshot.sh
#   Scripts/publish-snapshot.sh development
#   Scripts/publish-snapshot.sh path/to/scddata-2.0.sql [development|production]
#
# TEAM_ID and CONTAINER_ID are discovered from the Xcode project. Set either
# variable explicitly to override discovery.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT="$ROOT_DIR/SCD Class Helper.xcodeproj/project.pbxproj"
ENTITLEMENTS="$ROOT_DIR/SCD Class Helper.entitlements"
SCHEMA="$ROOT_DIR/CloudKit/schema.ckdb"
JSON_READER="$SCRIPT_DIR/read-snapshot-records.swift"
DUMP=""
ENVIRONMENT="production"
SOURCE_URL="https://media.strathspey.org/scddata/scddata-2.0.sql"
TEAM_ID="${TEAM_ID:-}"
CONTAINER_ID="${CONTAINER_ID:-}"

fail() {
    echo "Error: $*" >&2
    exit 1
}

phase() {
    echo
    echo "== $* =="
}

usage() {
    cat <<'EOF'
Usage:
  Scripts/publish-snapshot.sh
  Scripts/publish-snapshot.sh development
  Scripts/publish-snapshot.sh path/to/scddata-2.0.sql [development|production]

The zero-argument command downloads the latest Strathspey dump and updates the
production shared database.
EOF
}

case "$#" in
    0)
        ;;
    1)
        case "$1" in
            -h|--help)
                usage
                exit 0
                ;;
            development|production)
                ENVIRONMENT="$1"
                ;;
            *)
                DUMP="$1"
                ;;
        esac
        ;;
    2)
        DUMP="$1"
        ENVIRONMENT="$2"
        ;;
    *)
        usage
        exit 2
        ;;
esac

[[ "$ENVIRONMENT" == "development" || "$ENVIRONMENT" == "production" ]] ||
    fail "Environment must be development or production."

for tool in xcrun curl perl sqlite3; do
    command -v "$tool" >/dev/null 2>&1 || fail "Missing required command: $tool"
done

[[ -f "$PROJECT" ]] || fail "Cannot find the Xcode project at $PROJECT"
[[ -f "$ENTITLEMENTS" ]] || fail "Cannot find the app entitlements at $ENTITLEMENTS"
[[ -f "$SCHEMA" ]] || fail "Cannot find the CloudKit schema at $SCHEMA"
[[ -f "$JSON_READER" ]] || fail "Cannot find the CloudKit response reader at $JSON_READER"

if [[ -n "$DUMP" ]]; then
    [[ -f "$DUMP" ]] || fail "Dump does not exist: $DUMP"
else
    DUMP=""
fi

if [[ -z "$TEAM_ID" ]]; then
    while read -r key separator value rest; do
        if [[ "$key" == "DEVELOPMENT_TEAM" && "$separator" == "=" ]]; then
            TEAM_ID="${value%;}"
            break
        fi
    done < "$PROJECT"
fi

if [[ -z "$CONTAINER_ID" ]]; then
    CONTAINER_ID="$(/usr/libexec/PlistBuddy -c \
        "Print :com.apple.developer.icloud-container-identifiers:0" \
        "$ENTITLEMENTS" 2>/dev/null)" ||
        fail "Could not read the CloudKit container from the app entitlements."
fi

[[ -n "$TEAM_ID" ]] || fail "Could not discover the development team from the Xcode project."
[[ "$CONTAINER_ID" == iCloud.* ]] || fail "Invalid CloudKit container ID: $CONTAINER_ID"

work="$(mktemp -d "${TMPDIR:-/tmp}/SCDClassHelper-snapshot.XXXXXX")"
trap 'rm -rf "$work"' EXIT
records="$work/records.tsv"
records_error="$work/records-error.txt"
page="$work/records.json"
schema="$work/schema.ckdb"
schema_error="$work/schema-error.txt"
token_file="$work/token.txt"
db="$work/snapshot.sqlite"

query_records() {
    local destination="$1"
    local token=""
    local previous_token=""
    : > "$destination"

    while true; do
        local -a query_args=(
            cktool query-records
            --team-id "$TEAM_ID"
            --container-id "$CONTAINER_ID"
            --environment "$ENVIRONMENT"
            --database-type public
            --record-type DatabaseSnapshot
            --requested-fields version danceCount file
            --limit 200
        )
        if [[ -n "$token" ]]; then
            query_args+=(--continuation-token "$token")
        fi

        if ! xcrun "${query_args[@]}" > "$page" 2> "$records_error"; then
            echo "CloudKit query failed for $CONTAINER_ID ($ENVIRONMENT)." >&2
            cat "$records_error" >&2
            echo "If the user token expired, run:" >&2
            echo "  xcrun cktool save-token --type user" >&2
            return 1
        fi

        xcrun swift "$JSON_READER" "$page" "$destination" "$token_file" ||
            fail "Could not read the CloudKit query response."

        if [[ -s "$token_file" ]]; then
            previous_token="$token"
            token="$(cat "$token_file")"
            [[ "$token" != "$previous_token" ]] ||
                fail "CloudKit returned the same continuation token twice."
        else
            break
        fi
    done
}

phase "CloudKit preflight"
echo "Container: $CONTAINER_ID"
echo "Environment: $ENVIRONMENT"
if ! xcrun cktool export-schema \
    --team-id "$TEAM_ID" \
    --container-id "$CONTAINER_ID" \
    --environment "$ENVIRONMENT" \
    > "$schema" 2> "$schema_error"; then
    echo "CloudKit schema lookup failed for $CONTAINER_ID ($ENVIRONMENT)." >&2
    cat "$schema_error" >&2
    echo "If the management token expired, run:" >&2
    echo "  xcrun cktool save-token --type management" >&2
    exit 1
fi

if ! grep -q "RECORD TYPE DatabaseSnapshot" "$schema"; then
    if [[ "$ENVIRONMENT" == "production" ]]; then
        echo "Production CloudKit is missing the DatabaseSnapshot record type." >&2
        echo "Apple's CLI cannot deploy schemas directly to production." >&2
        echo "In CloudKit Console, deploy the development schema to production," >&2
        echo "then rerun this command. No snapshot records were changed." >&2
        exit 1
    fi
    echo "DatabaseSnapshot schema is missing; deploying the checked-in schema."
    if ! xcrun cktool import-schema \
        --team-id "$TEAM_ID" \
        --container-id "$CONTAINER_ID" \
        --environment "$ENVIRONMENT" \
        --validate \
        --file "$SCHEMA" \
        > /dev/null 2> "$schema_error"; then
        echo "CloudKit schema deployment failed for $CONTAINER_ID ($ENVIRONMENT)." >&2
        cat "$schema_error" >&2
        echo "If the management token expired, run:" >&2
        echo "  xcrun cktool save-token --type management" >&2
        exit 1
    fi
fi

query_records "$records"

phase "Download and build"
if [[ -z "$DUMP" ]]; then
    DUMP="$work/scddata.sql"
    echo "Downloading the current Strathspey database dump..."
    if ! curl -fSLo "$DUMP" "$SOURCE_URL"; then
        fail "Could not download the Strathspey database dump."
    fi
else
    echo "Using local dump: $DUMP"
fi

echo "Building SQLite snapshot..."
# The dump runs "-- START METADATA" into the inserts on one line; split it so
# the inserts aren't swallowed as part of that SQL comment.
perl -pe 's/-- START METADATA/-- START METADATA\n/' "$DUMP" | sqlite3 "$db"
sqlite3 "$db" "CREATE INDEX IF NOT EXISTS dance_ucname ON dance(ucname);"

phase "Validation"
integrity="$(sqlite3 "$db" "PRAGMA integrity_check;")"
[[ "$integrity" == "ok" ]] || fail "SQLite integrity check failed: $integrity"

version="$(sqlite3 "$db" "SELECT value FROM metadata WHERE key = 'dump_version';")"
dances="$(sqlite3 "$db" "SELECT COUNT(*) FROM dance;")"
publications="$(sqlite3 "$db" \
    "SELECT COUNT(*) FROM publication WHERE hasdances;")"
rscds_publications="$(sqlite3 "$db" \
    "SELECT COUNT(*) FROM publication WHERE hasdances AND rscds != 0;")"

[[ "$version" =~ ^[0-9]{8}$ ]] || fail "Invalid dump version: '$version'"
[[ "$(date -j -f "%Y%m%d" "$version" "+%Y%m%d" 2>/dev/null || true)" == "$version" ]] ||
    fail "Invalid dump date: '$version'"
[[ "$dances" =~ ^[0-9]+$ && "$dances" -gt 1000 ]] ||
    fail "Database looks wrong (version='$version', dances=$dances)"
[[ "$publications" =~ ^[0-9]+$ ]] ||
    fail "Could not read publication data."
[[ "$rscds_publications" =~ ^[0-9]+$ ]] ||
    fail "Could not read RSCDS publication data."

echo "Version: $version"
echo "Dances: $dances"
echo "Publications: $publications ($rscds_publications RSCDS)"

newest_existing=""
while IFS=$'\t' read -r record_name record_version record_count has_file; do
    [[ -n "$record_version" && "$record_version" =~ ^[0-9]{8}$ && "$has_file" == "1" ]] ||
        continue
    if [[ -z "$newest_existing" || "$record_version" > "$newest_existing" ]]; then
        newest_existing="$record_version"
    fi
done < "$records"

if [[ -n "$newest_existing" && "$newest_existing" > "$version" ]]; then
    fail "CloudKit already contains newer version $newest_existing; no records changed."
fi

phase "Publish"
matching_record=""
while IFS=$'\t' read -r record_name record_version record_count has_file; do
    if [[ "$record_version" == "$version" &&
          "$record_count" == "$dances" &&
          "$has_file" == "1" ]]; then
        matching_record="$record_name"
        break
    fi
done < "$records"

if [[ -n "$matching_record" ]]; then
    echo "Version $version is already published; reusing $matching_record."
else
    echo "Uploading version $version..."
    xcrun cktool create-record \
        --team-id "$TEAM_ID" \
        --container-id "$CONTAINER_ID" \
        --environment "$ENVIRONMENT" \
        --database-type public \
        --record-type DatabaseSnapshot \
        --fields-json "{\"version\":{\"type\":\"stringType\",\"value\":\"$version\"},\"danceCount\":{\"type\":\"int64Type\",\"value\":$dances},\"file\":{\"type\":\"assetType\",\"value\":\"FILE\"}}" \
        --asset-files "FILE=$db"
fi

phase "Verify and prune"
keep_current=""
for attempt in 1 2 3 4 5 6; do
    query_records "$records"
    while IFS=$'\t' read -r record_name record_version record_count has_file; do
        if [[ "$record_version" == "$version" &&
              "$record_count" == "$dances" &&
              "$has_file" == "1" &&
              -z "$keep_current" ]]; then
            keep_current="$record_name"
            break
        fi
    done < "$records"

    if [[ -n "$keep_current" ]]; then
        break
    fi
    if [[ "$attempt" -lt 6 ]]; then
        echo "Waiting for CloudKit to make the uploaded record queryable..."
        sleep 5
    fi
done

[[ -n "$keep_current" ]] ||
    fail "The published version could not be verified; no records were deleted."

previous_version=""
while IFS=$'\t' read -r record_name record_version record_count has_file; do
    [[ "$record_version" =~ ^[0-9]{8}$ && "$has_file" == "1" ]] || continue
    if [[ "$record_version" < "$version" &&
          ( -z "$previous_version" || "$record_version" > "$previous_version" ) ]]; then
        previous_version="$record_version"
    fi
done < "$records"

keep_previous=""
if [[ -n "$previous_version" ]]; then
    while IFS=$'\t' read -r record_name record_version record_count has_file; do
        if [[ "$record_version" == "$previous_version" && "$has_file" == "1" ]]; then
            keep_previous="$record_name"
            break
        fi
    done < "$records"
fi

deleted=0
while IFS=$'\t' read -r record_name record_version record_count has_file; do
    [[ -n "$record_name" ]] || continue
    if [[ "$record_name" == "$keep_current" || "$record_name" == "$keep_previous" ]]; then
        continue
    fi

    echo "Deleting superseded record ${record_name}${record_version:+ ($record_version)}..."
    xcrun cktool delete-record \
        --container-id "$CONTAINER_ID" \
        --environment "$ENVIRONMENT" \
        --database-type public \
        --record-name "$record_name" \
        --yes
    deleted=$((deleted + 1))
done < "$records"

echo
echo "Published version: $version"
echo "Dances: $dances"
echo "Rollback version: ${previous_version:-none}"
echo "Deleted records: $deleted"
echo "Done. Cloud clients will use version $version."
