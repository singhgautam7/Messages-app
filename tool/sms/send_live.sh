#!/bin/sh
# usage: send_live.sh [-s SERIAL] [--limit N] [--category C] [--delay SEC]   (CORPUS=file overrides)
exec python3 -I "$(dirname "$0")/send_live.py" "$@"
