# Tiscord LiveKit nodes

Run a dedicated voice host with LiveKit and Caddy. This package deploys upstream LiveKit. It contains no Tiscord database, API, web client or user signing key.

On a Linux machine with Docker Compose v2, Bash, curl and OpenSSL, point a DNS-only A record at the host. Open TCP 80/443/7881 and UDP 50000–50100 on both firewalls. Keep 7880 private. Allow outgoing HTTPS to the API. Replace the two names below.

~~~sh
curl -fsSL https://raw.githubusercontent.com/TiscordRust/livekit/main/install.sh -o install-voice.sh
sudo TISCORD_PRIMARY_URL=https://api.example.org LIVEKIT_DOMAIN=voice.example.org bash install-voice.sh
~~~

For a fresh machine without Docker use [Tiscord Deploy](https://github.com/TiscordRust/deploy) and select voice only. To change the UDP range set LIVEKIT_UDP_START before installation and allow 101 consecutive ports.

## Pair and maintain

1. Run `sudo /opt/tiscord-livekit/manage credentials` privately on the voice host. Treat the two key fields as secrets. Never send the .env file to users.
2. On the main host open **/admin/#nodes → LiveKit regions**. Add the WSS and HTTPS endpoints, country, region, capacity and unique credentials. Check RoomService and enable the destination for a channel. Join from two networks, verify audio both ways and check the last signed webhook. For a full-feature default use **/admin/#config → Voice & LiveKit** instead and restart the API. Use distinct nodes for these roles.
3. Back up /opt/tiscord-livekit privately. Use `manage status`, `logs`, `stop`, `start` or `update` with sudo. Drain rooms first. Updates pull images and reuse existing credentials. To pin or roll back an image, set LIVEKIT_IMAGE in .env to a published tag or digest and run update.

Existing installations managed by the server's edge installer should continue using their existing CLI until a planned migration. Do not install two voice stacks on the same ports.

[راهنمای فارسی اتصال نود و انتخاب کشور](https://github.com/TiscordRust/server/blob/main/deploy/REGIONS.fa.md)
