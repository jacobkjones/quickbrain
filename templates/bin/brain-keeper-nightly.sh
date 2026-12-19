#!/usr/bin/env bash
set -euo pipefail
umask 077
export QUICKBRAIN_CONFIG=__CONFIG_SHELL__
export QUICKBRAIN_STATE=__STATE_SHELL__
exec python3 __DREAM_SHELL__ dream
