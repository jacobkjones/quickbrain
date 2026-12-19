#!/usr/bin/env bash
# Allow real utilities only. No host agent CLIs or systemctl in fixtures.
set -eu
mkdir -p "$1"
for utility in tee bash env python3 dirname basename mkdir chmod cp ln rm cat grep sed awk date tr head tail readlink mktemp git touch id cut sort wc ls realpath cmp find diff flock systemd-analyze sleep; do
  if path=$(type -P "$utility"); then ln -sf "$path" "$1/$utility"; fi
done
