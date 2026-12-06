#!/bin/sh
# bin/backup a bin/restore so skutočným Dockerom (socket hosta). Cesty sú rovnaké ako na
# hoste, aby ich Docker vedel pripojiť; projekt má vlastný názov a na konci sa zmaže.
# Kontroly sa spúšťajú cez sh -c '…': premenné v apostrofoch sú zámerné.
# shellcheck disable=SC2016
# shellcheck source=test/lib.sh
. /t/lib.sh
W=$1
export COMPOSE_PROJECT_NAME="$2" TMPDIR="$W/tmp"
mkdir -p "$TMPDIR"
# shellcheck disable=SC2317 # volá ju trap
cleanup() {
  for d in "$W/a" "$W/b"; do [ -d "$d" ] && (cd "$d" && docker compose down -v >/dev/null 2>&1); done
  docker volume rm "${COMPOSE_PROJECT_NAME}_nginx_certs" >/dev/null 2>&1
  # Súbory vytvorené ako root zmazať tu: na Linuxe ich test/run ako bežný používateľ zmazať nevie.
  cd / && rm -rf "$W/a" "$W/b" "$W/z.tar.gz" "$W/tmp"
}
trap cleanup EXIT
cp -a /src "$W/a" && cd "$W/a" || exit 2
answers free a.example.sk b.example.sk c.example.sk me@example.sk 203.0.113.10 198.51.100.20 100.80.0.1 100.66.0.128/28 "" "" \
  100.64.0.0/24 100.64.0.11 100.64.0.12 100.64.0.13 100.64.0.14 100.64.0.21 100.64.0.22 100.64.0.23 100.64.0.24 \
  psk "" "" "" "" "" "" "" | sh bin/setup >/dev/null 2>&1
mkdir -p wireguard && echo wg >wireguard/wg0.conf
docker compose up -d postgresstaging postgresproduction >/dev/null 2>&1
for e in staging production; do
  i=0; until docker compose exec -T "postgres$e" pg_isready -h 127.0.0.1 -U postgres -q 2>/dev/null; do i=$((i + 1)); [ $i -lt 60 ] || break; sleep 1; done
  docker compose exec -T "postgres$e" psql -U postgres -qc 'create database "slovensko-sk-api"'
  docker compose exec -T "postgres$e" psql -U postgres -d slovensko-sk-api -qc "create table t(n int); insert into t select generate_series(1, 500)"
done
docker volume create "${COMPOSE_PROJECT_NAME}_nginx_certs" >/dev/null
docker run --rm -v "${COMPOSE_PROJECT_NAME}_nginx_certs:/v" alpine sh -c 'echo CERT > /v/c.pem'

sh bin/backup >/tmp/out 2>&1
check "bin/backup vytvoril archív" sh -c 'ls backups/*.tar.gz >/dev/null 2>&1'
check "dump databáz je úplný" sh -c '! grep -q "neúplný" /tmp/out'
cp backups/*.tar.gz "$W/z.tar.gz"
docker compose down -v >/dev/null 2>&1
docker volume rm "${COMPOSE_PROJECT_NAME}_nginx_certs" >/dev/null 2>&1

cp -a /src "$W/b" && cd "$W/b" || exit 2
i=0; : >/tmp/in; while [ $i -lt 21 ]; do echo >>/tmp/in; i=$((i + 1)); done
echo a >>/tmp/in
sh bin/restore ../z.tar.gz --no-start </tmp/in >/tmp/out 2>&1
check "súbory mimo gitu obnovené" sh -c '[ -s .env ] && [ -s secrets/govnet_psk ] && [ "$(cat wireguard/wg0.conf)" = wg ]'
for e in staging production; do
  check "databáza $e obnovená (500 riadkov)" \
    sh -c "[ \"\$(docker compose exec -T postgres$e psql -U postgres -d slovensko-sk-api -Atc 'select count(*) from t')\" = 500 ]"
done
check "certifikát Let's Encrypt obnovený" \
  sh -c "[ \"\$(docker run --rm -v ${COMPOSE_PROJECT_NAME}_nginx_certs:/v:ro alpine cat /v/c.pem)\" = CERT ]"
sh bin/restore ../z.tar.gz --no-start </tmp/in >/tmp/out 2>&1
check "druhá obnova nič neprepíše" sh -c 'grep -q "ponechané, už tu je: .env" /tmp/out && grep -q "ponechané, nie je prázdne" /tmp/out && grep -q "staging: ponechaná" /tmp/out'
finish
