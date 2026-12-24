#!/usr/bin/env bash
# Shows what the background updater did. Usage: ./logs.sh [hours]  (default 12)
exec journalctl --user -u wow-addons --since "${1:-12} hours ago"
