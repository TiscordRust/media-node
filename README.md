# Tiscord media nodes

[English guide](https://tiscordrust.github.io/#/en/voice) · [راهنمای فارسی](https://tiscordrust.github.io/#/fa/voice) · [All projects](https://github.com/TiscordRust)

Run a dedicated media host with LiveKit and Caddy. This package deploys upstream LiveKit. It contains no Tiscord database, API, web client or user signing key.

On a Linux machine with Docker Compose v2, Bash, curl and OpenSSL, point a DNS-only A record at the host. Open TCP 80/443/7881 and UDP 3478, 40000–40999 and 50000–50100 on both firewalls. Keep 7880 private. Allow outgoing HTTPS to the API. Replace the two names below.

~~~sh
curl -fsSL https://raw.githubusercontent.com/TiscordRust/media-node/main/install.sh -o install-voice.sh
sudo TISCORD_PRIMARY_URL=https://api.example.org LIVEKIT_DOMAIN=voice.example.org bash install-voice.sh
~~~

For a fresh machine without Docker use [Tiscord Deploy](https://github.com/TiscordRust/deploy) and choose option 4 (Media node). To change the UDP range set LIVEKIT_UDP_START before installation and allow 101 consecutive ports.

## Regional media

Each room uses this node for microphone, camera, screen video and system audio with compatible clients and server. LiveKit provides authenticated TURN over UDP on 3478 with relay ports 40000–40999. RTC uses a separate UDP range. TURN/TLS for UDP-blocked networks requires separate TLS configuration. Keep server secrets on the node and Core. Never embed them in clients.

## Pair and maintain

![Add a LiveKit region with separate WSS and HTTPS endpoints](https://raw.githubusercontent.com/TiscordRust/docs/main/screenshots/media-region.png)

The example leaves credentials blank. Enter the private key and secret from the media host when you register the node.


1. Run `sudo /opt/tiscord-livekit/manage credentials` privately on the voice host. Treat the two key fields as secrets. Never send the .env file to users.
2. On the main host open **/admin/#nodes → LiveKit regions**. Add the WSS and HTTPS endpoints, country, region, capacity and unique credentials. Check RoomService and enable the destination for a channel. Join from two networks, verify audio both ways and check the last signed webhook. For a default destination use **/admin/#config → Voice & LiveKit** instead and restart the API. Use distinct nodes for these roles.
3. Back up /opt/tiscord-livekit privately. Use `manage status`, `logs`, `stop`, `start` or `update` with sudo. Drain rooms first. Updates pull images and reuse existing credentials. To pin or roll back an image, set LIVEKIT_IMAGE in .env to a published tag or digest and run update.

## Assign a channel

![Only Frankfurt is allowed for this channel](https://raw.githubusercontent.com/TiscordRust/docs/main/screenshots/channel-routing.png)

Open **Voice routing**, choose the destinations, clear **Default** for a fixed region and save. Changes apply when the next call starts. Verify camera and screen audio from two networks, then check the signed webhook timestamp. Live calls do not move automatically.

Existing installations managed by the server's edge installer should continue using their existing CLI until a planned migration. Do not install two voice stacks on the same ports.

[راهنمای فارسی اتصال نود و انتخاب کشور](https://github.com/TiscordRust/server/blob/main/deploy/REGIONS.fa.md)
