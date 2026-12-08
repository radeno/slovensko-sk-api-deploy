#!/bin/sh
# bin/setup so skutočným Docker CLI (compose, registry); výsledný .env pre test HAProxy ide do /out.
# Kontroly sa spúšťajú cez sh -c '…': premenné v apostrofoch sú zámerné.
# shellcheck disable=SC2016
# shellcheck source=test/lib.sh
. /t/lib.sh
fresh
answers free a.example.sk b.example.sk c.example.sk me@example.sk "" 203.0.113.10 198.51.100.20 100.80.0.1 100.66.0.128/28 "" "" \
  100.64.0.0/24 100.64.0.11 100.64.0.12 100.64.0.13 100.64.0.14 100.64.0.21 100.64.0.22 100.64.0.23 100.64.0.24 \
  psk "" "" "" "" "" "" "" | sh bin/setup >/tmp/out 2>&1
check "docker compose config prešiel" has /tmp/out "ok  docker compose config"
check "free image sa dá stiahnuť" has /tmp/out "slovensko-sk-api:latest sa dá stiahnuť"
docker compose config >/tmp/cfg
check "API používa image z .env" has /tmp/cfg "image: ghcr.io/slovensko-digital/slovensko-sk-api:latest"
check "HAProxy dostane adresy ÚPVS" sh -c 'grep -q "UPVS_FIX_IAM: 100.64.0.11" /tmp/cfg && grep -q "UPVS_PROD_USR: 100.64.0.24" /tmp/cfg'
check "IPsec dostane ÚPVS subnet" has /tmp/cfg "GOVNET_REMOTE_SUBNET: 100.64.0.0/24"
check "bez formulárov: bez clock_staging a worker_staging" sh -c '! docker compose config --services | grep -qE "^(clock|worker)_staging$"'
sed -i 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=eform-sync/' .env
check "profil eform-sync: clock_staging a worker_staging" sh -c 'docker compose config --services | grep -qx clock_staging && docker compose config --services | grep -qx worker_staging'
sed -i 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=/' .env
# Rails 5.2 v API odmietne v DATABASE_URL meno hosta s podčiarkovníkom (URI::InvalidURIError):
# preto sa služby PostgreSQL volajú postgresstaging a postgresproduction.
check "DATABASE_URL bez podčiarkovníka v mene hosta" sh -c '! grep -E "DATABASE_URL: postgres://[^@]*@[^:/]*_" /tmp/cfg'
# .env má práva 600 (root); test HAProxy ho číta mimo kontajnera ako bežný používateľ
cp .env /out/.env && chmod 644 /out/.env
sed -i '/^API_IMAGE=/d' .env
check "bez API_IMAGE compose odmietne" sh -c 'docker compose config -q 2>&1 | grep -q "API_IMAGE"'
finish
