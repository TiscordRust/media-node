#!/usr/bin/env bash
# Tiscord media-node installer. Also sourced by the EZ installer.
set -Eeuo pipefail

voice_fail() { printf 'LiveKit: %s\n' "$*" >&2; return 1; }

valid_host() {
  local label='[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
  [[ ${#1} -le 253 && "$1" =~ ^($label\.)+[a-zA-Z]{2,63}$ ]]
}

valid_api() {
  local port="${1##*:}"
  [[ "$1" == https://* ]] && valid_host "$(printf '%s' "${1#https://}" | cut -d: -f1)" || return 1
  [[ "${1#https://}" != *:* ]] || {
    [[ "${1#https://}" != *:*:* && "$port" =~ ^[1-9][0-9]{0,4}$ ]] && ((port <= 65535))
  }
}

# A single source for the remote edge and the optional local compose overlay.
render_voice() (
  set -eu
  umask 077
  local dir="$1" mode="$2" domain="$3" api="$4" key secret start end webhook
  valid_host "$domain" || voice_fail 'Use a DNS hostname without a port for LiveKit.'
  valid_api "$api" || voice_fail 'Expected an HTTPS API origin without a path.'
  [[ "${api,,}" != "https://${domain,,}" ]] || voice_fail 'Use separate API and LiveKit names.'
  start="${LIVEKIT_UDP_START:-50000}"
  if ! [[ "$start" =~ ^[1-9][0-9]{3,4}$ ]] || (( start < 1024 || start > 65435 )); then voice_fail 'Invalid UDP range.'; fi
  end=$((start + 100))
  if (( (start <= 3478 && end >= 3478) || (start <= 40999 && end >= 40000) )); then
    voice_fail 'RTC range overlaps TURN.'
  fi
  [[ "$mode" == edge || "$mode" == local ]] || voice_fail 'Expected edge or local.'
  [[ ! -e "$dir/livekit.generated.yaml" ]] || voice_fail 'Existing voice settings detected. Refusing to replace keys.'
  key="tiscord$(openssl rand -hex 8)"
  secret="$(openssl rand -hex 32)"
  [[ "$key" =~ ^tiscord[0-9a-f]{16}$ && "$secret" =~ ^[0-9a-f]{64}$ ]] || voice_fail 'Key generation failed.'
  webhook="$api"
  if [[ "$mode" == local ]]; then webhook=http://127.0.0.1:8080; fi
  cat >> "$dir/.env" <<EOF
LIVEKIT_DOMAIN=$domain
LIVEKIT_URL=wss://$domain
LIVEKIT_HTTP_URL=$(if [[ "$mode" == edge ]]; then echo "https://$domain"; else echo http://127.0.0.1:7880; fi)
LIVEKIT_API_KEY=$key
LIVEKIT_API_SECRET=$secret
LIVEKIT_UDP_START=$start
EOF
  chmod 600 "$dir/.env"
  cat > "$dir/livekit.generated.yaml" <<EOF
port: 7880
bind_addresses: ["127.0.0.1"]
rtc:
  tcp_port: 7881
  port_range_start: $start
  port_range_end: $end
  use_external_ip: true
turn:
  enabled: true
  udp_port: 3478
  relay_range_start: 40000
  relay_range_end: 40999
keys:
  $key: $secret
webhook:
  api_key: $key
  urls:
    - $webhook/api/livekit/webhook
EOF
  cat > "$dir/voice.yml" <<'EOF'
services:
  livekit:
    image: ${LIVEKIT_IMAGE:-livekit/livekit-server:latest}
    network_mode: host
    command: --config /etc/livekit.yaml
    restart: unless-stopped
    volumes:
      - ./livekit.generated.yaml:/etc/livekit.yaml:ro
  caddy:
    image: caddy:2-alpine
    network_mode: host
    restart: unless-stopped
    environment:
      LIVEKIT_DOMAIN: ${LIVEKIT_DOMAIN:?missing voice domain}
    volumes:
      - ./Caddyfile.voice:/etc/caddy/Caddyfile:ro
      - caddy-data:/data
      - caddy-config:/config
volumes:
  caddy-data:
  caddy-config:
EOF
  if [[ "$mode" == local ]]; then
    [[ -s "$dir/Caddyfile.core" ]] || voice_fail 'Missing API proxy configuration.'
    cp "$dir/Caddyfile.core" "$dir/Caddyfile.voice"
    printf '\n' >> "$dir/Caddyfile.voice"
    cat > "$dir/local-media.yml" <<'EOF'
services:
  tiscord:
    environment:
      TISCORD_MEDIA_MODE: local
      LIVEKIT_API_KEY: ${LIVEKIT_API_KEY:?missing voice key}
      LIVEKIT_API_SECRET: ${LIVEKIT_API_SECRET:?missing voice secret}
EOF
  fi
  cat >> "$dir/Caddyfile.voice" <<'EOF'
{$LIVEKIT_DOMAIN} {
    header X-Content-Type-Options nosniff
    reverse_proxy 127.0.0.1:7880
}
EOF
)

voice_prompt() {
  if [[ -z "$1" ]]; then
    printf '%s: ' "$2" >/dev/tty
    IFS= read -r REPLY </dev/tty
  else REPLY="$1"; fi
}

edge_install() {
  local dir=/opt/tiscord-livekit primary domain stage
  case "${1:-}" in
    --plan) echo 'LiveKit + Caddy only. TCP 80/443/7881, UDP 3478, 40000-40999 and 50000-50100. No database or Tiscord API.'; return ;;
    --render)
      [[ $# == 2 && -d "$2" && ! -e "$2/.env" ]] || voice_fail 'Supply a new staging directory.'
      [[ -z "$(ls -A "$2")" ]] || voice_fail 'Render directory must be empty.'
      dir="$2" ;;
    "") [[ $EUID == 0 && "$(uname -s)" == Linux ]] || voice_fail 'Use sudo on Linux.' ;;
    *) voice_fail 'Usage: install.sh [--plan | --render DIR]' ;;
  esac
  voice_prompt "${TISCORD_PRIMARY_URL:-}" 'Main API origin (https://api.example.org)'
  primary="${REPLY%/}"
  voice_prompt "${LIVEKIT_DOMAIN:-}" 'LiveKit hostname (voice.example.org)'
  domain="$REPLY"
  if ! valid_api "$primary" || ! valid_host "$domain"; then voice_fail 'Check API and voice hostnames.'; fi
  umask 077
  if [[ "${1:-}" != --render ]]; then
    [[ ! -e "$dir" ]] || voice_fail "Existing installation. Use sudo $dir/manage status or update."
    docker compose version >/dev/null || voice_fail 'Install Docker with Compose v2 first or use TiscordRust/deploy.'
    docker info >/dev/null
    curl -fsS --max-time 10 "$primary/readyz" >/dev/null || voice_fail 'The API readiness endpoint is unavailable.'
    stage="$(mktemp -d /opt/.tiscord-voice.XXXXXXXX)"
  else stage="$dir"; fi
  render_voice "$stage" edge "$domain" "$primary"
  printf 'TISCORD_PRIMARY_URL=%s\nCOMPOSE_FILE=voice.yml\nCOMPOSE_PROJECT_NAME=tiscord-livekit\n' "$primary" >> "$stage/.env"
  cat > "$stage/manage" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ -s .env && -s livekit.generated.yaml ]] || exit 1
dc() { docker compose -p tiscord-livekit -f voice.yml "$@"; }
case "${1:-status}" in
  status) dc ps ;;
  logs) dc logs --tail=80 livekit caddy ;;
  credentials)
    [[ -t 1 ]] || { echo 'Open this command in a private terminal.' >&2; exit 1; }
    grep -E '^LIVEKIT_(URL|HTTP_URL|API_KEY|API_SECRET)=' .env ;;
  update) dc pull; dc up -d ;;
  start) dc up -d ;;
  stop) dc stop ;;
  *) echo 'Usage: manage status|logs|credentials|update|start|stop' >&2; exit 1 ;;
esac
EOF
  chmod 700 "$stage/manage"
  printf 'Allow TCP 80, 443, 7881 and UDP 3478, 40000-40999 and %s-%s on this host and at the provider.\n' "${LIVEKIT_UDP_START:-50000}" "$((${LIVEKIT_UDP_START:-50000}+100))"
  if [[ "${1:-}" == --render ]]; then return; fi
  (cd "$stage" && docker compose config --quiet)
  mv -T "$stage" "$dir"
  "$dir/manage" start
  "$dir/manage" status
  printf 'Owner panel: %s/admin/#nodes\nWSS: wss://%s\nControl: https://%s\nPrivate pairing: sudo %s/manage credentials\n' "$primary" "$domain" "$domain" "$dir"
  curl -fsS --max-time 5 --retry 15 --retry-all-errors --retry-delay 3 "https://$domain/" >/dev/null ||
    voice_fail "Check DNS, TLS and provider firewall. See sudo $dir/manage logs"
  echo 'LiveKit HTTPS ready. Check RoomService in the owner panel and verify a two-way call.'
}

if [[ "${BASH_SOURCE[0]:-}" == "$0" || -z "${BASH_SOURCE[0]:-}" ]]; then edge_install "$@"; fi
