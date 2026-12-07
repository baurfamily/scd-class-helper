#!/bin/sh

set -eu

repository_path="${CI_PRIMARY_REPOSITORY_PATH:?CI_PRIMARY_REPOSITORY_PATH is not set}"
secrets_file="${repository_path}/Secrets.xcconfig"

if [ -f "${secrets_file}" ]; then
    echo "Using existing Secrets.xcconfig"
    exit 0
fi

: "${NEW_RELIC_TOKEN:?Set NEW_RELIC_TOKEN in the Xcode Cloud workflow}"
: "${OTEL_API_KEY:?Set OTEL_API_KEY in the Xcode Cloud workflow}"

otel_endpoint="${OTEL_ENDPOINT:-https://otlp.nr-data.net}"
umask 077

cat > "${secrets_file}" <<EOF
NEW_RELIC_TOKEN = ${NEW_RELIC_TOKEN}
OTEL_API_KEY = ${OTEL_API_KEY}
OTEL_ENDPOINT = ${otel_endpoint}
EOF

echo "Created Secrets.xcconfig from Xcode Cloud environment"
