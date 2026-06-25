#!/usr/bin/env bash
# Build machin-cms into one native binary.
set -euo pipefail
cd "$(dirname "$0")"
MACHIN="${MACHIN:-machin}"
"$MACHIN" encode src/bson.src src/mongo.src src/machweb.src src/cms.src > cms.mfl
"$MACHIN" build cms.mfl -o machcms
echo "built ./machcms"
