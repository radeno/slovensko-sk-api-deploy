#!/bin/sh
# Kontajner ipsec so skutočným strongSwanom (vlastný network namespace, nie host network):
# načíta konfiguráciu z .env a PSK a nabehne aj po reštarte toho istého kontajnera (ako po reštarte servera).
# Kontroly sa spúšťajú cez sh -c '…': premenné v apostrofoch sú zámerné.
# shellcheck disable=SC2016
# shellcheck source=test/lib.sh
. /t/lib.sh
W=$1
name=$2
img=$name-image
# shellcheck disable=SC2317 # volá ju trap
cleanup() { docker rm -f "$name" >/dev/null 2>&1; docker rmi "$img" >/dev/null 2>&1; }
trap cleanup EXIT

docker build -q -t "$img" /src/ipsec >/dev/null || { fail "build image ipsec"; finish; }
printf '%s\n' 'tajny psk' >"$W/psk"
docker run -d --name "$name" --cap-add NET_ADMIN --cap-add NET_RAW \
  -e GOVNET_LOCAL=192.0.2.10 -e GOVNET_PEER=198.51.100.20 -e GOVNET_PEER_ID=100.80.0.1 \
  -e GOVNET_SUBNET=100.66.0.128/28 -e GOVNET_REMOTE_SUBNET=100.64.0.0/24 \
  -e UPVS_FIX_SOURCE=100.66.0.133 -e UPVS_PROD_SOURCE=100.66.0.138 \
  -v "$W/psk:/run/secrets/govnet_psk:ro" "$img" >/dev/null

# loaded N: čaká, kým charon N-krát načíta PSK, a vráti, či kontajner beží
# shellcheck disable=SC2317 # volá ju check
loaded() {
  i=0
  while [ "$(docker logs "$name" 2>&1 | grep -c "loaded ike secret 'ike-upvs'")" -lt "$1" ]; do
    i=$((i + 1)); [ "$i" -le 30 ] || return 1
    sleep 1
  done
  sleep 3
  [ "$(docker inspect -f '{{.State.Running}}' "$name")" = true ]
}
check "nabehol a načítal PSK" loaded 1
check "spojenie upvs načítané" sh -c "docker exec $name swanctl --list-conns | grep -q '^upvs:'"
check "dummy0 so source IP" sh -c "docker exec $name ip -4 addr show dummy0 | grep -q 100.66.0.133/8"
check "IPsec policy pre ÚPVS subnet" sh -c "docker exec $name ip xfrm policy | grep -q 'dst 100.64.0.0/24'"
check "žiadna bypass policy pre 100.0.0.0/8" sh -c "! docker exec $name ip xfrm policy | grep -q '^src 100.0.0.0/8 dst 100.0.0.0/8'"

docker restart -t 5 "$name" >/dev/null
check "po reštarte kontajnera nabehol znova" loaded 2
check "po reštarte spojenie upvs načítané" sh -c "docker exec $name swanctl --list-conns | grep -q '^upvs:'"
finish
