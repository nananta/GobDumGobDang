#!/bin/zsh
# Double-click this file, or run it from Terminal, to start the Gob Dum Gob Dang server.

set -euo pipefail

cd "$(dirname "$0")"

find_node() {
  if command -v node >/dev/null 2>&1; then
    command -v node
    return
  fi
  for candidate in /opt/homebrew/bin/node /usr/local/bin/node; do
    if [[ -x "$candidate" ]]; then
      echo "$candidate"
      return
    fi
  done
  return 1
}

port="${PORT:-8787}"
local_url="http://127.0.0.1:${port}"

lan_urls() {
  local iface address
  for iface in en0 en1; do
    address="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    if [[ -n "$address" ]]; then
      echo "http://${address}:${port}"
    fi
  done
}

print_urls() {
  echo "Play on this Mac: ${local_url}"
  local url
  while IFS= read -r url; do
    [[ -n "$url" ]] && echo "On this Wi-Fi: ${url}"
  done < <(lan_urls)
}

if ! NODE="$(find_node)"; then
  echo "Node.js is required to start the game server."
  echo "Install it from https://nodejs.org and try again."
  exit 1
fi

if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "The game server is already running."
  print_urls
  open "$local_url"
  exit 0
fi

echo "Starting Gob Dum Gob Dang…"
print_urls
echo "Leave this window open while you play. Press Control-C to stop the server."
echo

(sleep 0.6 && open "$local_url") &
exec "$NODE" server.js
