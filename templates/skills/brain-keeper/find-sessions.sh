#!/usr/bin/env bash
# List source candidates without reading their contents. Argument: lookback days.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$HERE/keeper.py" inventory --days "${1:-14}"
