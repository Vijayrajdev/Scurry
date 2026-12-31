#!/bin/bash
# Owner only. Usage: scripts/approve.sh "Name" DEVICE-CODE [days]   (365 days if left out)
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -ge 2 ] || { echo 'Usage: scripts/approve.sh "Name" DEVICE-CODE [days]'; exit 1; }
mkdir -p dist/licences
FILE="dist/licences/$(printf '%s' "$1" | tr -cs 'A-Za-z0-9' '-')-$(date +%Y%m%d-%H%M%S).scurrylicense"
swift run -q scurry-license issue --name "$1" --device "$2" --days "${3:-365}" --out "$FILE"
