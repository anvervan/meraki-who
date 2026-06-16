#!/usr/bin/env bash
# meraki-who.sh — show who is on the network and data usage over the last hour
#
# Usage:
#   meraki-who.sh                  run once
#   meraki-who.sh --watch          refresh every 30 seconds (default)
#   meraki-who.sh --watch 60       refresh every 60 seconds
#   meraki-who.sh --client <N>     show traffic destinations for client row N

set -euo pipefail

API_KEY="${MERAKI_API_KEY:?Please set the MERAKI_API_KEY environment variable}"
NETWORK_ID="${MERAKI_NETWORK_ID:?Please set the MERAKI_NETWORK_ID environment variable}"
BASE_URL="https://api.meraki.com/api/v1"
TIMESPAN=3600  # 1 hour in seconds

# ── arg parsing ────────────────────────────────────────────────────────────────

WATCH=false
INTERVAL=30
CLIENT_ROW=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --watch)
      WATCH=true
      if [[ $# -gt 1 && "$2" =~ ^[0-9]+$ ]]; then
        INTERVAL="$2"
        shift
      fi
      ;;
    --client)
      if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ ]]; then
        echo "Usage: $0 --client <row number>" >&2
        exit 1
      fi
      CLIENT_ROW="$2"
      shift
      ;;
    *)
      echo "Usage: $0 [--watch [seconds]] [--client <N>]" >&2
      exit 1
      ;;
  esac
  shift
done

# ── helpers ────────────────────────────────────────────────────────────────────

meraki_get() {
  curl -s -L \
    -H "X-Cisco-Meraki-API-Key: ${API_KEY}" \
    -H "Content-Type: application/json" \
    "${BASE_URL}${1}"
}

divider() { printf '%*s\n' 80 '' | tr ' ' '─'; }

# ── main report ────────────────────────────────────────────────────────────────

run_report() {
  CLIENTS_JSON=$(meraki_get "/networks/${NETWORK_ID}/clients?timespan=${TIMESPAN}&perPage=100")
  export CLIENTS_JSON

  if echo "$CLIENTS_JSON" | grep -q '"errors"'; then
    echo "  ERROR from Meraki API:"
    echo "$CLIENTS_JSON" | python3 -c "import sys,json; d=json.load(sys.stdin); print('  ' + '\n  '.join(d.get('errors', [str(d)])))"
    return 1
  fi

  echo ""
  echo "  Meraki Network: DUBAI2014"
  echo "  Report window : last 1 hour"
  if $WATCH; then
    echo "  Refreshing    : every ${INTERVAL}s  (Ctrl+C to stop)"
  fi
  echo "  Generated     : $(date)"
  divider

  printf "  %-3s  %-24s  %-17s  %-15s  %-10s  %-9s  %-10s  %-10s  %s\n" \
    "#" "Description / Hostname" "MAC" "IP" "Status" "Link" "Upload" "Download" "Connection"
  divider

  python3 -c "
import sys, json, os

data = json.loads(os.environ['CLIENTS_JSON'])

def human(b):
    b = b or 0
    if b >= 1_073_741_824: return f'{b/1_073_741_824:.2f} GB'
    if b >= 1_048_576:     return f'{b/1_048_576:.2f} MB'
    if b >= 1_024:         return f'{b/1_024:.2f} KB'
    return f'{b} B'

def sort_key(c):
    online = 0 if c.get('status') == 'Online' else 1
    usage  = c.get('usage') or {}
    total  = (usage.get('sent') or 0) + (usage.get('recv') or 0)
    return (online, -total)

data.sort(key=sort_key)

for i, c in enumerate(data, 1):
    desc   = c.get('description') or c.get('dhcpHostname') or c.get('hostname') or 'Unknown'
    mac    = c.get('mac') or '—'
    ip     = c.get('ip') or c.get('ip6') or '—'
    status = c.get('status') or '—'
    usage  = c.get('usage') or {}
    sent   = usage.get('sent') or 0
    recv   = usage.get('recv') or 0
    ssid   = c.get('ssid') or ''
    vlan   = c.get('vlan') or ''
    conn   = ssid if ssid else (f\"VLAN {vlan}\" if vlan else (c.get('recentDeviceName') or '—'))
    dot    = '●' if status == 'Online' else '○'
    link   = c.get('recentDeviceConnection') or '—'
    link   = '📶 WiFi  ' if link == 'Wireless' else ('🔌 Wired ' if link == 'Wired' else link)
    print(f'  {i:<3}  {desc[:24]:<24}  {mac:<17}  {ip:<15}  {dot} {status:<8}  {link:<9}  {human(sent):<10}  {human(recv):<10}  {conn}')

total_sent = sum((c.get('usage') or {}).get('sent') or 0 for c in data)
total_recv = sum((c.get('usage') or {}).get('recv') or 0 for c in data)
online_n   = sum(1 for c in data if c.get('status') == 'Online')
print()
print(f'  Clients seen  : {len(data)} total  ({online_n} online, {len(data)-online_n} offline in window)')
print(f'  Total upload  : {human(total_sent)}')
print(f'  Total download: {human(total_recv)}')
" 2>&1

  divider
  echo ""
}

# ── client traffic drill-down ──────────────────────────────────────────────────

run_client_traffic() {
  local row="$1"

  # Fetch clients to resolve row number → client id + description
  CLIENTS_JSON=$(meraki_get "/networks/${NETWORK_ID}/clients?timespan=${TIMESPAN}&perPage=100")
  export CLIENTS_JSON

  # Extract client id and name for the requested row
  read -r CLIENT_ID CLIENT_DESC < <(python3 -c "
import json, os, sys

data = json.loads(os.environ['CLIENTS_JSON'])

def sort_key(c):
    online = 0 if c.get('status') == 'Online' else 1
    usage  = c.get('usage') or {}
    total  = (usage.get('sent') or 0) + (usage.get('recv') or 0)
    return (online, -total)

data.sort(key=sort_key)
row = int('${row}')
if row < 1 or row > len(data):
    print('', '')
    sys.exit(0)
c = data[row - 1]
desc = c.get('description') or c.get('dhcpHostname') or c.get('hostname') or 'Unknown'
print(c['id'], desc)
" 2>&1)

  if [[ -z "$CLIENT_ID" ]]; then
    echo "  Error: client row ${row} not found. Run without --client to see the table." >&2
    exit 1
  fi

  TRAFFIC_JSON=$(meraki_get "/networks/${NETWORK_ID}/clients/${CLIENT_ID}/trafficHistory?perPage=100")
  export TRAFFIC_JSON CLIENTS_JSON

  echo ""
  echo "  Traffic destinations — ${CLIENT_DESC} (row ${row})"
  echo "  Generated : $(date)"
  divider

  printf "  %-30s  %-22s  %-6s  %-6s  %-10s  %s\n" \
    "Destination" "Application" "Proto" "Port" "Download" "Upload"
  divider

  python3 -c "
import json, os

traffic = json.loads(os.environ['TRAFFIC_JSON'])

def human(b):
    b = b or 0
    if b >= 1_073_741_824: return f'{b/1_073_741_824:.2f} GB'
    if b >= 1_048_576:     return f'{b/1_048_576:.2f} MB'
    if b >= 1_024:         return f'{b/1_024:.2f} KB'
    return f'{b} B'

# Aggregate by destination + application in case of multiple time buckets
from collections import defaultdict
agg = defaultdict(lambda: {'recv': 0, 'sent': 0, 'proto': '', 'port': 0, 'app': ''})
for t in traffic:
    key = (t.get('destination') or '—', t.get('application') or '—')
    agg[key]['recv']  += t.get('recv') or 0
    agg[key]['sent']  += t.get('sent') or 0
    agg[key]['proto']  = t.get('protocol') or '—'
    agg[key]['port']   = t.get('port') or 0
    agg[key]['app']    = t.get('application') or '—'

# Sort by total bytes descending
rows = sorted(agg.items(), key=lambda x: -(x[1]['recv'] + x[1]['sent']))

if not rows:
    print('  No traffic history available for this client.')
else:
    for (dest, app), v in rows:
        port = str(v['port']) if v['port'] else '—'
        print(f\"  {dest[:30]:<30}  {app[:22]:<22}  {v['proto']:<6}  {port:<6}  {human(v['recv']):<10}  {human(v['sent'])}\")
" 2>&1

  divider
  echo ""
}

# ── entry point ────────────────────────────────────────────────────────────────

if [[ -n "$CLIENT_ROW" ]]; then
  run_client_traffic "$CLIENT_ROW"
elif $WATCH; then
  while true; do
    clear
    run_report
    sleep "$INTERVAL"
  done
else
  run_report
fi
