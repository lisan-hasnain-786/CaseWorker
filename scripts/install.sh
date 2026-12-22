#!/bin/bash
# Run by the "Install" scheme: puts the built app in Applications and opens it.
set -euo pipefail
APP="$BUILT_PRODUCTS_DIR/CaseWorker.app"
codesign --verify --deep --strict "$APP"
pkill -x "CaseWorker" 2>/dev/null || true
sleep 1
rm -rf "/Applications/CaseWorker.app"
ditto "$APP" "/Applications/CaseWorker.app"
open "/Applications/CaseWorker.app"
