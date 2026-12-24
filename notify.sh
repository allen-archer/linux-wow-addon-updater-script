#!/usr/bin/env bash
# Runs update.sh and sends a desktop notification for anything new. Run by the systemd timer.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEEN="$DIR/notified"  # manual-download lines already notified, so they don't repeat every run

rc=0
out="$("$DIR/update.sh")" || rc=$?  # still notify whatever got done before a failure
[[ -z "$out" ]] || echo "$out"  # into the journal, so logs show what each run did
touch "$SEEN"
new="$(grep -vxFf "$SEEN" <<< "$out" || true)"
grep 'manual download' <<< "$out" > "$SEEN" || true

if [[ -n "$new" ]]; then
    body="$(sed -e 's/&/\&amp;/g; s/</\&lt;/g' -e 's#\(https://[^ ]*\)#<a href="\1">\1</a>#' <<< "$new")"
    notify-send -a "WoW Addons" "WoW addons" "$body"
fi
exit "$rc"
