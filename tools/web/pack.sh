#!/bin/bash
# Export the Web build and pack it for Cloudflare Pages (files must be under 25 MB).
set -e
cd /home/claude/youreacard
rm -rf build/web && mkdir -p build/web
timeout 600 /tmp/godot/Godot_v4.7.1-stable_linux.x86_64 --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -v native_photos | grep -iE "^ERROR" || true
cd build/web
gzip -9 index.wasm index.pck
python3 ../../tools/web/shim.py
printf "/index.html\n  Cache-Control: no-cache\n/index.js\n  Cache-Control: no-cache\n/*.gz\n  Cache-Control: no-cache\n" > _headers
ls -la | awk '{print $5, $9}'
