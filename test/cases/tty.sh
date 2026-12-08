#!/bin/sh
# bin/setup v skutočnom termináli (script): skryté zadávanie, PSK dvakrát, odpoveď „áno“.
# Kontroly sa spúšťajú cez sh -c '…': premenné v apostrofoch sú zámerné.
# shellcheck disable=SC2016
# shellcheck source=test/lib.sh
. /t/lib.sh
export PATH="/t/stub:$PATH"
fresh
mkdir -p security_production/sts && echo x >security_production/sts/x_prod.keystore
typed() { while IFS= read -r l; do sleep 0.2; printf '%s\n' "$l"; done; }
answers free a.example.sk b.example.sk c.example.sk me@example.sk "" 203.0.113.10 198.51.100.20 100.80.0.1 100.66.0.128/28 "" "" \
  100.64.0.0/24 100.64.0.11 100.64.0.12 100.64.0.13 100.64.0.14 100.64.0.21 100.64.0.22 100.64.0.23 100.64.0.24 \
  TAJNE1 INE TAJNE1 TAJNE1 "" "" "" "" "" SOLKS SOLPK "" "" | typed | script -qec bin/setup /dev/null >/tmp/out 2>&1
check "rozdielne PSK: opýta sa znova" has /tmp/out "líšia sa, ešte raz"
check "PSK uložený" sh -c 'printf "TAJNE1\n" | cmp -s - secrets/govnet_psk'
check "salt uložené" sh -c 'grep -qx UPVS_KS_SALT=SOLKS .env_production && grep -qx UPVS_PK_SALT=SOLPK .env_production'
i=0; : >/tmp/in; while [ $i -lt 21 ]; do echo >>/tmp/in; i=$((i + 1)); done
answers áno TAJNE2 TAJNE2 >>/tmp/in
typed </tmp/in | script -qec bin/setup /dev/null >/tmp/out2 2>&1
check "„áno“ nahradí PSK" sh -c 'printf "TAJNE2\n" | cmp -s - secrets/govnet_psk'
check "pôvodný PSK zálohovaný" sh -c 'ls secrets/govnet_psk.*.bak >/dev/null 2>&1'
check "secrets sa nezobrazili" sh -c '! grep -qE "TAJNE|INE|SOLKS|SOLPK" /tmp/out /tmp/out2'
finish
