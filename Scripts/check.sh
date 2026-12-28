#!/bin/bash
# The WindowServer hit tests need the test point to stay unobstructed.
# Serial execution also keeps all tests on one shared, immutable module revision.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 0 || ( $# == 1 && "$1" == --stage ) ]] || { echo "Scripts/check.sh [--stage]" >&2; exit 2; }
bash Scripts/verify.sh "$@"
bash Scripts/test.sh
node --test Server/service.test.mjs
bash Scripts/community.sh
bash Scripts/smoke.sh
bash Scripts/focus.sh
bash Scripts/placement.sh
bash Scripts/qa.sh controls
bash Scripts/smoke.sh --presentation
bash Scripts/lifecycle.sh "$@"
bash Scripts/QA/Capture.sh "$@"
