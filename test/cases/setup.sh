#!/bin/sh
# bin/setup na jednej distribúcii (dash, busybox…), s náhradou za docker.
# Kontroly sa spúšťajú cez sh -c '…': premenné v apostrofoch sú zámerné.
# shellcheck disable=SC2016
# shellcheck source=test/lib.sh
. /t/lib.sh
# shellcheck source=/dev/null
echo "$(. /etc/os-release; echo "$PRETTY_NAME"), shell $(readlink -f /bin/sh)"

fresh
check "bez Dockeru skončí a odkáže na README" \
  sh -c 'bin/setup </dev/null >/tmp/o 2>&1; [ $? = 1 ] && grep -q "najprv treba Docker" /tmp/o'
check "ako bežný používateľ bez sudo/doas skončí s chybou" \
  sh -c 'su -s /bin/sh nobody -c "cd /w && sh bin/setup" </dev/null >/tmp/o 2>&1; grep -q "spustite ako root" /tmp/o'

export PATH="/t/stub:$PATH"

# Nová inštalácia, s chybnými odpoveďami pomedzi
fresh
mkdir -p security_staging/sts security_production/sts
echo x >security_staging/sts/sub1_fix.keystore
echo x >security_production/sts/x_prod.keystore
answers maybe premium bad_host a.example.sk b.example.sk c.example.sk nope me@example.sk a \
  203.0.113.10 198.51.100.20 100.80.0.1 100.66.0.130/28 100.66.0.128/28 "" "" \
  100.64.0.0/24 10.0.0.1 100.64.0.11 100.64.0.12 100.64.0.13 100.64.0.14 100.64.0.21 100.64.0.22 100.64.0.23 100.64.0.24 \
  'p$k #1' \
  "" "" "" "" \
  "" 'soľ ks$' 'pk' "" "" >/tmp/in
bin/setup </tmp/in >/tmp/out 2>&1
check "chybné odpovede odmietnuté (5×)" [ "$(count /tmp/out 'neplatná hodnota')" -eq 5 ]
check "pri subnete navrhne začiatok" has /tmp/out "nemysleli ste 100.66.0.128/28?"
check "adresa mimo ÚPVS subnetu odmietnutá" has /tmp/out "musí to byť adresa z 100.64.0.0/24"
check ".env: premium image" line .env "API_IMAGE=ghcr.io/slovensko-digital/premium-slovensko-sk-api:latest"
check ".env: source IP FIX = 5. adresa" line .env "UPVS_FIX_SOURCE=100.66.0.133"
check ".env: source IP PROD = 10. adresa" line .env "UPVS_PROD_SOURCE=100.66.0.138"
check ".env: adresy ÚPVS" sh -c 'grep -qx UPVS_FIX_IAM=100.64.0.11 .env && grep -qx UPVS_PROD_USR=100.64.0.24 .env'
check "PSK uložený presne (aj s \$, #, medzerou)" sh -c "printf '%s\n' 'p\$k #1' | cmp -s - secrets/govnet_psk"
check "salt so znakmi v apostrofoch" line .env_production "UPVS_KS_SALT='soľ ks\$'"
check "subjekt STS ponúknutý z keystoru" line .env_production "STS_HEALTH_SUBJECT=x"
check "synchronizácia eForm zapnutá: profil v .env" line .env "COMPOSE_PROFILES=eform-sync"
check "EFORM_SYNC_SUBJECT = STS subjekt FIX" line .env_staging "EFORM_SYNC_SUBJECT=sub1"
check "SECRET_KEY_BASE vygenerovaný (128 hex)" grep -qxE 'SECRET_KEY_BASE=[0-9a-f]{128}' .env_staging
check "práva 600 a 700" sh -c 'for f in .env .env_staging .env_production secrets/govnet_psk; do [ "$(stat -c %a $f)" = 600 ] || exit 1; done; [ "$(stat -c %a secrets)" = 700 ]'

# Opätovné spustenie: všetko Enter
echo "FOO=bar" >>.env
i=0; : >/tmp/in; while [ $i -lt 22 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "neznáma premenná v .env ponechaná" line .env "FOO=bar"
check "zapnutá synchronizácia ostala zapnutá" line .env "COMPOSE_PROFILES=eform-sync"
check "PSK ponechaný" has /tmp/out "secrets/govnet_psk: ponechaný"
bin/setup </tmp/in >/tmp/out 2>&1
check "tretie spustenie: .env bez zmeny" has /tmp/out ".env: bez zmeny"

# Zmena hodnoty: zápis a záloha
answers "" new.example.sk >/tmp/in; i=0; while [ $i -lt 20 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "zmenená doména zapísaná" line .env "STAGING_HOST=new.example.sk"
check "pôvodný .env zálohovaný" sh -c 'ls .env.*.bak >/dev/null 2>&1'

# Starší .env_staging bez EFORM_SYNC_SUBJECT pri zapnutej synchronizácii: opýta sa naň
sed -i '/^EFORM_SYNC_SUBJECT=/d' .env_staging
i=0; : >/tmp/in; while [ $i -lt 23 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "chýbajúci EFORM_SYNC_SUBJECT doplnený" line .env_staging "EFORM_SYNC_SUBJECT=sub1"

# Vypnutie synchronizácie: iné profily ostanú, EFORM_SYNC_SUBJECT sa už nepýta
sed -i 's/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=iny,eform-sync/' .env
answers "" "" "" "" "" n >/tmp/in; i=0; while [ $i -lt 22 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "vypnutá: iné profily ostali" line .env "COMPOSE_PROFILES=iny"
check "vypnutá: oznámi, že EFORM_SYNC_SUBJECT sa nepoužije" has /tmp/out "synchronizácia eForm je vypnutá"

# Starší .env bez COMPOSE_PROFILES a .env_staging so synchronizáciou: ponúkne ju zapnutú (ako doteraz)
sed -i '/^COMPOSE_PROFILES=/d' .env
i=0; : >/tmp/in; while [ $i -lt 22 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "starší .env: synchronizácia ostala zapnutá" line .env "COMPOSE_PROFILES=eform-sync"

# Práva: súbory a adresáre so secrets čitateľné pre ostatných sa opravia
chmod 664 .env_staging
mkdir -p security_staging/tls wireguard && echo x >security_staging/tls/upvs_fix.truststore && echo x >wireguard/wg0.conf
chmod 755 security_staging security_staging/tls wireguard && chmod 644 security_staging/tls/upvs_fix.truststore wireguard/wg0.conf
i=0; : >/tmp/in; while [ $i -lt 22 ]; do echo >>/tmp/in; i=$((i + 1)); done
bin/setup </tmp/in >/tmp/out 2>&1
check "práva .env_staging opravené na 600" mode .env_staging 600
check "security_* a wireguard/ len pre vlastníka" sh -c '[ -z "$(find security_staging wireguard -perm /077)" ]'
check "oprava práv vypísaná" has /tmp/out ".env_staging: 664 -> 600"
# Nová inštalácia bez formulárov (default): bez profilu a bez otázky na EFORM_SYNC_SUBJECT
fresh
mkdir -p security_staging/sts && echo x >security_staging/sts/sub1_fix.keystore
answers free a.example.sk b.example.sk c.example.sk me@example.sk "" 203.0.113.10 198.51.100.20 100.80.0.1 100.66.0.128/28 "" "" \
  100.64.0.0/24 100.64.0.11 100.64.0.12 100.64.0.13 100.64.0.14 100.64.0.21 100.64.0.22 100.64.0.23 100.64.0.24 \
  psk "" "" "" "" "" "" "" "" >/tmp/in
bin/setup </tmp/in >/tmp/out 2>&1
check "bez formulárov: prázdny COMPOSE_PROFILES" line .env "COMPOSE_PROFILES="
check "bez formulárov: prázdny EFORM_SYNC_SUBJECT" line .env_staging "EFORM_SYNC_SUBJECT="
check "bez formulárov: na EFORM_SYNC_SUBJECT sa nepýta" sh -c '! grep -q "EFORM_SYNC_SUBJECT, " /tmp/out'
finish
