# IPsec tunel do GovNetu (NASES), cez ktorý slovensko-sk-api dosiahne ÚPVS.
# strongSwan 5.9, nastavený cez swanctl.
FROM alpine:3.22

# Stav jadra ako pri systémovom strongSwane na Ubuntu:
# - bez bypass-lan (v Alpine zapnutý, v Ubuntu nie): vyňal by z IPsec subnety lokálnych interfaces,
#   aj 100.0.0.0/8 z dummy0, a spojenia na ÚPVS by obišli tunel;
# - bez routing table 220: ÚPVS je dostupné cez route 100.0.0.0/8 na dummy0 a IPsec policy.
RUN apk add --no-cache strongswan iproute2 \
 && sed -i 's/^\(\s*load\s*=\s*\).*/\1no/' /etc/strongswan.d/charon/bypass-lan.conf \
 && grep -q 'load = no' /etc/strongswan.d/charon/bypass-lan.conf \
 && printf 'charon {\n  install_routes = no\n  routing_table = 0\n}\n' > /etc/strongswan.d/zz-local.conf

COPY --chmod=755 entrypoint.sh /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
