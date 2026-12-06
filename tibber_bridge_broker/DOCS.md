# Tibber Bridge Broker

A tiny, isolated MQTT broker whose only job is to accept the connection from an
**offline Tibber Pulse IR bridge**, so the bridge firmware believes it is
"connected" and stops its offline LED animation. You can then control the bridge
LED from Home Assistant (via the official [Tibber Pulse Local](https://github.com/marq24/ha-tibber-pulse-local) integration).

This broker does **not** touch your main Mosquitto broker. It listens only on
port **8885** (TLS, anonymous) and is meant only for the bridge.

## Why a separate broker?
The IR bridge firmware connects **anonymously** (no username/password) and always
over TLS, validating the server certificate against its own `ca_cert`. The official
Mosquitto add-on does not allow anonymous logins and already occupies its ports, so
the bridge cannot use it. This add-on provides exactly the anonymous TLS listener the
bridge needs, nothing more.

## Setup
1. Generate a CA + server certificate for your HA IP and copy them to
   `/share/tibber_broker/` as `ca.pem`, `server.pem`, `server.key`
   (see `tools/setup-local-broker.sh` in this repo). The private key
   never leaves your machine/HA.
2. Start this add-on. Check the log: it should say
   `starting anonymous TLS broker on :8885`.
3. Point the bridge at `mqtts://<HA-IP>:8885` with `ca_cert` = your `ca.pem`
   (one-time device change; make a full backup first).

## Security
Anonymous access is safe here because this broker is isolated and only reachable
on port 8885 for the bridge. Do not use it as your general-purpose broker.
