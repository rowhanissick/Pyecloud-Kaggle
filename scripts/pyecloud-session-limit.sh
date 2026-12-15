#!/bin/bash
# Stop the desktop after PYECLOUD_SESSION_LIMIT minutes (0 = no limit).
set -u
MIN="${PYECLOUD_SESSION_LIMIT:-0}"
case "$MIN" in ''|*[!0-9]*) exit 0 ;; esac
[ "$MIN" -gt 0 ] || exit 0
sleep $((MIN * 60))
bash /usr/local/bin/pyecloud-stop
