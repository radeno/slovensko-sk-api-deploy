#!/bin/sh
# Beží v host network: IPsec policies a SA sú v jadre hosta. Hodnoty sú z .env
# (pozri .env.example), PSK zo súboru secrets/govnet_psk.
set -eu

: "${GOVNET_LOCAL:?}" "${GOVNET_PEER:?}" "${GOVNET_PEER_ID:?}" "${GOVNET_SUBNET:?}"
: "${GOVNET_REMOTE_SUBNET:?}" "${UPVS_FIX_SOURCE:?}" "${UPVS_PROD_SOURCE:?}"
PSK_FILE=/run/secrets/govnet_psk
[ -s "$PSK_FILE" ] || { echo "chýba $PSK_FILE" >&2; exit 1; }

# Source IP, ktoré pridelil NASES (z nich HAProxy posiela na ÚPVS).
# S /8: tak je ÚPVS (100.64.x) dostupné cez route na dummy0 a IPsec policy.
ip link show dummy0 >/dev/null 2>&1 || ip link add dummy0 type dummy
for a in "$UPVS_FIX_SOURCE" "$UPVS_PROD_SOURCE"; do
  ip addr replace "$a/8" dev dummy0
done
ip link set dummy0 up

# Parametre podľa NASES, v tvare swanctl (rezerva 9 min ako margintime v ipsec.conf:
# reauth lifetime 86400 s - 9 min, rekey tunela 3600 s - 9 min).
umask 077
cat > /etc/swanctl/conf.d/upvs.conf <<EOF
connections {
  upvs {
    version = 2
    local_addrs = $GOVNET_LOCAL
    remote_addrs = $GOVNET_PEER
    proposals = aes256-sha512-ecp521
    mobike = no
    keyingtries = 3
    dpd_delay = 60s
    reauth_time = 85860s
    over_time = 540s
    local {
      auth = psk
      id = $GOVNET_LOCAL
    }
    remote {
      auth = psk
      id = $GOVNET_PEER_ID
    }
    children {
      upvs {
        mode = tunnel
        local_ts = $GOVNET_SUBNET
        remote_ts = $GOVNET_REMOTE_SUBNET
        esp_proposals = aes256-sha512-ecp521
        rekey_time = 3060s
        life_time = 3600s
        start_action = trap
        dpd_action = restart
      }
    }
  }
}
secrets {
  ike-upvs {
    id-local = $GOVNET_LOCAL
    id-remote = $GOVNET_PEER_ID
    secret = 0s$(tr -d '\n' < "$PSK_FILE" | base64 | tr -d '\n')
  }
}
EOF

# Pri reštarte toho istého kontajnera (napr. po reštarte servera) ostávajú súbory z minulého behu:
# so starým socketom by swanctl nižšie nečakal na nový a skončil s „Connection refused“.
rm -f /var/run/charon.vici /var/run/charon.pid

# charon beží ako používateľ ipsec a konfiguráciu si sám neprečíta: načíta sa ako root
# cez vici, keď charon nabehne.
/usr/lib/strongswan/charon &
pid=$!
trap 'kill -TERM "$pid"' TERM INT
i=0
until [ -S /var/run/charon.vici ] && swanctl --stats >/dev/null 2>&1; do
  kill -0 "$pid" 2>/dev/null || { echo "charon skončil pri štarte" >&2; exit 1; }
  i=$((i + 1)); [ "$i" -le 30 ] || { echo "charon nenabehol" >&2; exit 1; }
  sleep 1
done
swanctl --load-all --noprompt

# Signál preruší wait; potom počkať, kým charon skončí (zmaže SA).
set +e
wait "$pid"; status=$?
if kill -0 "$pid" 2>/dev/null; then wait "$pid"; status=$?; fi
exit "$status"
