#!/usr/bin/env bash
# Runs update.sh and sends a desktop notification for anything new. Run by the systemd timer.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEEN="$DIR/notified"  # manual-download lines already notified, so they don't repeat every run

NOTIFY_MANUAL_EVERY_RUN=false
[[ ! -f "$DIR/config" ]] || source "$DIR/config"

rc=0
out="$("$DIR/update.sh")" || rc=$?  # still notify whatever got done before a failure
[[ -z "$out" ]] || echo "$out"  # into the journal, so logs show what each run did
touch "$SEEN"
if [[ "$NOTIFY_MANUAL_EVERY_RUN" == true ]]; then
    new="$out"
else
    new="$(grep -vxFf "$SEEN" <<< "$out" || true)"
fi
grep 'manual download' <<< "$out" > "$SEEN" || true

if [[ -n "$new" ]]; then
    # truncate [names] past 30 chars before escaping, so entities don't count toward the length
    body="$(sed -e 's/^\[\([^]]\{30\}\)[^]]\+\]/[\1…]/' -e 's/&/\&amp;/g; s/</\&lt;/g' -e 's#\(https://[^ ]*\)#<a href="\1">\1</a>#' <<< "$new")"
    notify-send -a "WoW Addons" -h string:desktop-entry:wow-addons "WoW addons" "$body"
fi
exit "$rc"
