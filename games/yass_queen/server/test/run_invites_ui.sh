#!/bin/bash
# Invites without waiting screens: local stand-in server, scripted Ben, Godot as Ana.
GODOT=${GODOT:-godot}
cd "$(dirname "$0")"
rm -f /tmp/yqr_*.txt /tmp/yqi_code.txt /tmp/yqi_code2.txt /tmp/yqi_ready.txt /tmp/yqp_code.txt
node --experimental-strip-types --no-warnings run_server.ts > /tmp/yqi_server.log 2>&1 &
SRV=$!
sleep 1.5
node --experimental-strip-types --no-warnings ${BEN:-invite_b.ts} > /tmp/yqi_b.log 2>&1 &
B=$!
cd ../../../..
YAC_SERVER=http://127.0.0.1:54321 timeout 300 ${GODOT_RUN:-$GODOT --headless} --path . -s res://games/yass_queen/tests/${TEST:-invites_ui}.gd 2>&1 | grep -E "^A |INVITES|PUSH|REMATCH|HOME|SCRIPT|ERROR: [^NGC]" | grep -v gdextension | head -40
sleep 1
kill $B $SRV 2>/dev/null
echo "--- Ben"; cat /tmp/yqi_b.log
echo "--- server errors"; grep -iE "error|exception" /tmp/yqi_server.log | head -10
