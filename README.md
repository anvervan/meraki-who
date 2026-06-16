# meraki-who

A command-line tool that shows who is on your Cisco Meraki network and their data usage over the last hour.

## Features

- Lists all clients seen in the past hour with hostname, MAC address, IP, online status, connection type (WiFi/Wired), and upload/download usage
- Clients sorted by status (online first) then total data usage
- `--watch` mode to auto-refresh at a configurable interval
- `--client <N>` drill-down to see traffic destinations for a specific client (sites, apps, protocols, ports)

## Requirements

- `bash`
- `curl`
- `python3`
- A Cisco Meraki account with API access enabled

## Setup

Set the following environment variables:

```bash
export MERAKI_API_KEY="your-api-key"
export MERAKI_NETWORK_ID="your-network-id"
```

To find your API key: Meraki Dashboard → your profile (top-right) → API access.  
To find your network ID: Meraki Dashboard → Network-wide → General, or via the Meraki API.

Make the script executable:

```bash
chmod +x meraki-who.sh
```

## Usage

```bash
# Run once
./meraki-who.sh

# Auto-refresh every 30 seconds
./meraki-who.sh --watch

# Auto-refresh every 60 seconds
./meraki-who.sh --watch 60

# Show traffic destinations for client in row 3
./meraki-who.sh --client 3
```

## Example output

```
  Meraki Network: DUBAI2014
  Report window : last 1 hour
  Generated     : Mon Jun 16 10:00:00 UTC 2026
────────────────────────────────────────────────────────────────────────────────
  #    Description / Hostname   MAC                IP               Status      Link       Upload      Download    Connection
────────────────────────────────────────────────────────────────────────────────
  1    MacBook-Pro              aa:bb:cc:dd:ee:ff  192.168.1.10     ● Online    📶 WiFi    12.34 MB    98.76 MB    HomeWiFi
  2    iPhone                   11:22:33:44:55:66  192.168.1.11     ● Online    📶 WiFi    1.20 MB     8.50 MB     HomeWiFi
  3    Smart-TV                 aa:11:bb:22:cc:33  192.168.1.20     ○ Offline   🔌 Wired   0 B         540.00 KB   VLAN 10

  Clients seen  : 3 total  (2 online, 1 offline in window)
  Total upload  : 13.54 MB
  Total download: 107.81 MB
```
