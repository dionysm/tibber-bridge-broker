# Tibber Bridge Broker

A tiny Home Assistant add-on that lets an **offline Tibber Pulse IR bridge** show the
LED color you set in Home Assistant — no Tibber cloud, no internet.

[![Add repository to my Home Assistant](https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Fdionysm%2Ftibber-bridge-broker)

## Why you need this

The [Tibber Pulse Local](https://github.com/marq24/ha-tibber-pulse-local) integration
can control the bridge LED (the `Bridge LED` light entity). But the bridge firmware only
*shows* a custom color once it has an MQTT connection. An offline bridge never gets one,
so it keeps blinking its error animation no matter what you set.

This add-on gives the bridge a local broker to connect to. The firmware is happy,
the error animation stops, and the LED follows Home Assistant.

**Who needs it:** only people who run the IR bridge without internet. If your bridge is
online (talks to Tibber), you don't need this add-on.

### Why not the Mosquitto add-on I already have?

The bridge connects **anonymously** (it has no username/password setting) over TLS.
The official Mosquitto add-on refuses anonymous logins by design. This add-on is a
separate, minimal Mosquitto that accepts the bridge — on its own port (`8885`), with
nothing else on it. Your main broker is not touched.

## What you need

- Home Assistant OS or Supervised (add-ons)
- The [Tibber Pulse Local](https://github.com/marq24/ha-tibber-pulse-local) integration
  with the `Bridge LED` entity
- A computer with `bash`, `openssl` and `curl` (macOS or Linux) on the same network
- The bridge admin password (printed on the bridge / QR code)
- SSH access to Home Assistant (e.g. the *Terminal & SSH* add-on) to copy 3 files

## Setup

### 1. Create certificates and point the bridge at Home Assistant

```bash
git clone https://github.com/dionysm/tibber-bridge-broker.git
cd tibber-bridge-broker
BRIDGE_IP=192.168.1.50 BRIDGE_PW='your-bridge-password' HA_IP=192.168.1.10 \
  ./tools/setup-local-broker.sh
```

The script:

1. creates a small certificate authority and a server certificate for your HA IP
   (in `certs/`, never leaves your machine except to your HA),
2. **saves a full backup of the bridge settings first** (`backups/bridge-full-*.json`),
3. only then tells the bridge to use `HA_IP:8885` and trust your certificate, and
   reboots it.

### 2. Copy the certificates to Home Assistant

```bash
ssh root@192.168.1.10 'mkdir -p /share/tibber_broker'
scp certs/ca.pem certs/server.pem certs/server.key root@192.168.1.10:/share/tibber_broker/
```

### 3. Install and start the add-on

1. Click the button at the top, or go to **Settings → Add-ons → Add-on Store → ⋮ →
   Repositories** and add `https://github.com/dionysm/tibber-bridge-broker`.
2. Install **Tibber Bridge Broker** and start it.

### 4. Check it works

The add-on log should show, within a minute or two:

```
[tibber-broker] starting anonymous TLS broker on :8885
New client connected from 192.168.1.50 ...
```

Now change the color of the `Bridge LED` entity in Home Assistant — the LED follows.

## Firmware support

Tested with bridge firmware **`1545-f70d583a`**. The setup script reads the bridge
firmware first and **refuses to run on `2062-...` or newer**: that firmware moved the
console to a WebSocket and this tooling does not speak it yet. An offline bridge keeps
its old firmware (no OTA), so this only matters if your bridge was online and updated.

## Troubleshooting

| Log says | Fix |
|---|---|
| `Missing certificates in /share/tibber_broker` | Step 2 not done, or files misnamed (`ca.pem`, `server.pem`, `server.key`). Restart the add-on after copying. |
| No `New client connected` | Bridge still rebooting — wait 1–2 min. Check `HA_IP` was right and port `8885` isn't blocked. |
| Bridge connects, LED still blinks | Set a color on the `Bridge LED` entity once (effect *custom*). |
| You changed your HA IP | Re-run the script with the new `HA_IP` and copy the certs again. |

## Undo

The script's backup holds the original `mqtt_url`, `mqtt_port` and `ca_cert`. Restore
those three values in the bridge web UI (or a factory reset), then remove the add-on.

## Security

- Anonymous access is limited to this add-on's own port. It carries no real data — the
  bridge just needs *a* connection. Don't use it as a general broker.
- The private key in `certs/` and the backup in `backups/` contain secrets. They are
  git-ignored; keep them private.

## Credits

LED control lives in [marq24/ha-tibber-pulse-local](https://github.com/marq24/ha-tibber-pulse-local).
This add-on only covers the offline case. Not affiliated with Tibber.

## License

Apache-2.0, see [LICENSE](LICENSE). Mosquitto itself is EPL-2.0 / BSD-3-Clause and is pulled as the official `eclipse-mosquitto` image at install time, not shipped here.
