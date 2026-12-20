#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
compose() {
  if [[ -n "${COMPOSE:-}" ]]; then "$COMPOSE" "$@"; else docker compose "$@"; fi
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export TISCORD_PRIMARY_URL=https://api.example.org LIVEKIT_DOMAIN=voice.example.org
mkdir "$tmp/edge" "$tmp/bad"
bash install.sh --render "$tmp/edge" > "$tmp/output"
bash -n "$tmp/edge/manage"
(
  cd "$tmp/edge"
  [[ $(stat -c %a .env) == 600 && $(stat -c %a livekit.generated.yaml) == 600 ]]
  grep -Fq 'https://api.example.org/api/livekit/webhook' livekit.generated.yaml
  grep -Fq 'udp_port: 3478' livekit.generated.yaml
  grep -Fq 'relay_range_end: 40999' livekit.generated.yaml
  key=$(sed -n 's/^LIVEKIT_API_SECRET=//p' .env)
  [[ ${#key} == 64 ]]
  grep -Fq "$key" livekit.generated.yaml
  if grep -Fq "$key" "$tmp/output"; then exit 1; fi
  [[ $(compose config --services | sort | xargs) == 'caddy livekit' ]]
  if [[ "${RUN_DOCKER:-}" == 1 ]]; then
    compose run --rm --no-deps caddy caddy validate --config /etc/caddy/Caddyfile
    compose up -d livekit
    curl -fsS --retry 12 --retry-all-errors --retry-delay 2 http://127.0.0.1:7880/ >/dev/null
    # UDP 3478 is 0D96 in the kernel socket table.
    grep -qi ':0D96 ' /proc/net/udp /proc/net/udp6
    compose down
  fi
)
if bash install.sh --render "$tmp/edge" 2>/dev/null; then exit 1; fi
if LIVEKIT_UDP_START=39950 bash install.sh --render "$tmp/bad" 2>/dev/null; then exit 1; fi
for bad in https://user@host.example https://api.example.org/a https://voice.example.org http://example.org https://example.org:90000; do
  if TISCORD_PRIMARY_URL=$bad bash install.sh --render "$tmp/bad" 2>/dev/null; then exit 1; fi
  [[ ! -e "$tmp/bad/.env" ]]
done
echo 'Voice node checks passed.'
