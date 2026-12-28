#!/bin/bash
set -euo pipefail
exec bash "$(dirname "$0")/qa.sh" live-preview "$@"
