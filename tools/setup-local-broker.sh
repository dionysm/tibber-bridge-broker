#!/usr/bin/env bash
#
# setup-local-broker.sh — one-time setup to let an OFFLINE Tibber Pulse IR bridge
# keep its MQTT connection on a local, anonymous TLS broker (this repo's
# "Tibber Bridge Broker" add-on), so the LED can be controlled from Home Assistant.
#
# It (1) generates a CA + server certificate, (2) makes a FULL BACKUP of the
# bridge parameters, and only THEN (3) points the bridge at the local broker.
# Nothing on the bridge is changed before the backup exists.
#
# Requirements: bash, openssl, curl.
#
# Usage:
#   BRIDGE_IP=192.168.x.x BRIDGE_PW=<bridge-admin-pw> HA_IP=192.168.x.x \
#     ./setup-local-broker.sh
#
# After it runs: copy ./certs/{ca,server}.pem and server.key to your HA under
# /share/tibber_broker/, then install + start the "Tibber Bridge Broker" add-on.
set -euo pipefail

: "${BRIDGE_IP:?set BRIDGE_IP (IP of the Tibber bridge)}"
: "${BRIDGE_PW:?set BRIDGE_PW (the bridge admin password, from the QR code)}"
: "${HA_IP:?set HA_IP (your Home Assistant IP — the broker runs there)}"
PORT="${BROKER_PORT:-8885}"

cd "$(dirname "$0")/.."
mkdir -p certs backups
TS="$(date +%Y%m%d-%H%M%S)"

echo "==> 0/3  Checking bridge reachability and firmware (${BRIDGE_IP})"
set +e
TEST_JSON=$(curl -sf -u "admin:${BRIDGE_PW}" "http://${BRIDGE_IP}/test.json")
RC=$?
set -e
if [ "${RC}" -ne 0 ] || [ -z "${TEST_JSON}" ]; then
  echo "    could not reach the bridge at ${BRIDGE_IP} (wrong IP or password?) - aborting"
  exit 1
fi
FW=$(printf '%s' "${TEST_JSON}" | grep -a -o '"esp32_fw_v"[^,}]*' | grep -a -o '[0-9][0-9]*-[0-9a-f]*' | head -1)
FWNUM=${FW%%-*}
if [ -z "${FWNUM}" ]; then
  echo "    WARNING: could not read firmware version from test.json - continuing anyway"
elif [ "${FWNUM}" -ge 2062 ]; then
  echo "    bridge firmware is ${FW} (>= 2062)."
  echo "    That firmware moved the console to a WebSocket and is NOT supported by"
  echo "    this script. Aborting - the bridge was not changed."
  exit 1
else
  echo "    firmware ${FW} - supported (pre-2062)"
fi

echo "==> 1/3  Generating CA + server certificate (IP SAN ${HA_IP})"
if [ ! -f certs/ca.pem ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout certs/ca.key -out certs/ca.pem -subj "/CN=Tibber Local Broker CA" >/dev/null 2>&1
  echo "    new CA created (certs/ca.pem)"
else
  echo "    reusing existing certs/ca.pem"
fi
openssl req -newkey rsa:2048 -nodes -keyout certs/server.key -out certs/server.csr \
  -subj "/CN=${HA_IP}" >/dev/null 2>&1
openssl x509 -req -in certs/server.csr -CA certs/ca.pem -CAkey certs/ca.key \
  -CAcreateserial -days 3650 -out certs/server.pem \
  -extfile <(printf "subjectAltName=IP:%s" "${HA_IP}") >/dev/null 2>&1
rm -f certs/server.csr
chmod 600 certs/*.key
echo "    certs/ca.pem, certs/server.pem, certs/server.key ready"

echo "==> 2/3  Full backup of bridge parameters (BEFORE any change)"
BACKUP="backups/bridge-full-${TS}.json"
umask 177
curl -sf -u "admin:${BRIDGE_PW}" "http://${BRIDGE_IP}/params.json" -o "${BACKUP}" || {
  echo "    could not read the bridge at ${BRIDGE_IP} (wrong IP or password?) - aborting, bridge not touched"
  rm -f "${BACKUP}"; exit 1; }
umask 022
test -s "${BACKUP}" || { echo "backup failed/empty — aborting, bridge not touched"; exit 1; }
COUNT=$(grep -o '"name"' "${BACKUP}" | wc -l | tr -d ' ')
echo "    saved ${BACKUP} (mode 600) - ${COUNT} params"

echo "==> 3/3  Pointing the bridge at the local broker (${HA_IP}:${PORT})"
con() { curl -sf -u "admin:${BRIDGE_PW}" --form-string "cmd=$1" "http://${BRIDGE_IP}/console.json"; }
# upload our CA so the bridge trusts the local broker (ca_cert via web endpoint)
curl -sf -u "admin:${BRIDGE_PW}" --form-string "k=ca_cert" \
  --form-string "v=$(cat certs/ca.pem)" "http://${BRIDGE_IP}/params.json" >/dev/null
con "param_set 8 ${HA_IP}"   >/dev/null   # mqtt_url
con "param_set 11 ${PORT}"   >/dev/null   # mqtt_port
con "param_store"            >/dev/null   # persist
echo "    stored. rebooting the bridge..."
con "reboot" >/dev/null 2>&1 || true      # reboot drops the connection; ignore

cat <<NEXT

Done. Next steps (one time):
  1. Copy the certificates to your Home Assistant:
       scp certs/ca.pem     root@${HA_IP}:/share/tibber_broker/ca.pem
       scp certs/server.pem root@${HA_IP}:/share/tibber_broker/server.pem
       scp certs/server.key root@${HA_IP}:/share/tibber_broker/server.key
     (create /share/tibber_broker first; the add-on reads them from there)
  2. In HA: Settings -> Add-ons -> Store -> (dots) -> Repositories ->
       add  https://github.com/dionysm/tibber-bridge-broker
     then install + start "Tibber Bridge Broker".
  3. Wait ~1 min; the add-on log should show a connection from ${BRIDGE_IP}.

To revert the bridge, restore mqtt_url / mqtt_port / ca_cert from ${BACKUP}.
NEXT
