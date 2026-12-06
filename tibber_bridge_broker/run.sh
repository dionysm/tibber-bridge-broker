#!/bin/sh
# Start a minimal anonymous TLS MQTT broker for the Tibber Pulse bridge.
set -e
CERTDIR=/share/tibber_broker
WORK=/tmp/tibber_broker
CONF="$WORK/tibber_broker.conf"

if [ ! -f "$CERTDIR/server.pem" ] || [ ! -f "$CERTDIR/server.key" ] || [ ! -f "$CERTDIR/ca.pem" ]; then
  echo "[tibber-broker] Missing certificates in $CERTDIR (need ca.pem, server.pem, server.key)."
  echo "[tibber-broker] Generate them with tools/setup-local-broker.sh and restart this add-on."
  while true; do sleep 3600; done
fi

# Copy certs to a container-local dir so mosquitto (runs as user 'mosquitto')
# can read them regardless of the source file permissions in /share.
mkdir -p "$WORK"
cp "$CERTDIR/ca.pem" "$CERTDIR/server.pem" "$CERTDIR/server.key" "$WORK/"
chmod 644 "$WORK/ca.pem" "$WORK/server.pem" "$WORK/server.key"

cat > "$CONF" <<CONF
persistence false
log_dest stdout
listener 8885
cafile $WORK/ca.pem
certfile $WORK/server.pem
keyfile $WORK/server.key
require_certificate false
allow_anonymous true
CONF

echo "[tibber-broker] starting anonymous TLS broker on :8885"
exec mosquitto -c "$CONF"
