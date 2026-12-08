# Kontrola servera (`bin/check`)

`bin/check` nič nemení: overí služby, porty, `/health` oboch prostredí (API pri tom volá ÚPVS cez tunel) a IPsec.
Pri probléme skončí s kódom 1, takže sa dá použiť aj v monitoringu.

## Ukážka

```
Služby
  ✓ clock_staging  Up 27 hours
  ✓ haproxy  Up 27 hours
  ✓ ipsec  Up 27 hours
  ✓ nginx-proxy  Up 27 hours
  ✓ nginx-proxy-acme  Up 27 hours
  ✓ postgresproduction  Up 27 hours
  ✓ postgresstaging  Up 27 hours
  ✓ redis_production  Up 27 hours
  ✓ redis_staging  Up 27 hours
  ✓ web_production  Up 27 hours
  ✓ web_staging  Up 27 hours
  ✓ wireguard  Up 27 hours
  ✓ worker_staging  Up 27 hours
Synchronizácia eForm
  ✓ zapnutá (profil eform-sync)
Porty
  ✓ verejný 443 (haproxy)
  ✓ verejný 80 (nginx-proxy, Let's Encrypt)
  ✓ 8443 len pre haproxy
  ✓ ÚPVS STS pre kontajnery (172.17.0.1:8581)
  ✓ WireGuard 51820/udp
  ✓ IPsec 500, 4500/udp
Health (API volá ÚPVS STS cez tunel)
  ✓ upvs-fix.example.sk
  ✓ upvs.example.sk
IPsec
  ✓ IKE ESTABLISHED
  ✓ CHILD_SA INSTALLED
  ✓ IPsec policy v jadre
Certifikáty HTTPS (Let's Encrypt)
  ✓ upvs-fix.example.sk platí do 2027-01-18
  ✓ upvs.example.sk platí do 2027-01-18
Certifikáty ÚPVS FIX (truststore web_staging)
  ✓ iamwse.upvsfix.gov.sk:8581 platí do 2027-09-30
  …
Certifikáty ÚPVS PROD (truststore web_production)
  ! eschranka1.slovensko.sk:443 vyprší 2027-01-18 (o 41 dní)
  …
OK
```

## Čo kontroluje

| Časť | Čo overí |
| --- | --- |
| Služby | všetky služby z compose bežia (`Up`) |
| Synchronizácia eForm | zapnutá (profil `eform-sync`) a `.env_staging` má `EFORM_SYNC_SUBJECT`; vypnutá a nezostali po nej kontajnery |
| Porty | 443 a 80 počúvajú pre internet; 8443 len na `127.0.0.1` (zvonka nedostupný); HAProxy pre kontajnery na `172.17.0.1:8581`; WireGuard 51820/udp; IPsec 4500/udp |
| Health | `/health` FIX aj PROD vráti `pass`. API pri tom získa token zo STS na ÚPVS a zavolá službu eForm, takže prejde celou cestou: nginx-proxy → API → HAProxy → IPsec → ÚPVS |
| Certifikáty HTTPS | nginx-proxy má certifikát Let's Encrypt pre obe domény a ten platí ešte aspoň 21 dní (obnovuje sa sám 30 dní pred koncom; `!` od 60 dní) |
| Certifikáty ÚPVS | certifikát, ktorý každá služba ÚPVS (STS, WS, eSchránka, UIR, USR; FIX aj PROD) posiela cez tunel, je v truststore API a platí ešte aspoň 21 dní (`!` od 60 dní). Hranice: `CERT_WARN_DAYS`, `CERT_FAIL_DAYS` |
| IPsec | IKE spojenie s NASES nadviazané, tunel (CHILD_SA) nainštalovaný, IPsec policy pre ÚPVS subnet v jadre hosta a žiadna bypass policy pre 100.0.0.0/8 (s ňou by spojenia na ÚPVS obišli tunel) |

## Časté problémy

| Hlásenie | Príčina | Čo spraviť |
| --- | --- | --- |
| `✗ upvs-fix…: HTTP 502 bez JSON (API sa po štarte rozbieha…)` | API (JRuby) štartuje 1–2 minúty po reštarte servera alebo kontajnera | počkať a spustiť `bin/check` znova |
| `✗ upvs-fix…: fail sts:response_time` | volanie služby eForm na ÚPVS zlyhalo; často odstávka ÚPVS (vráti HTML odstávkovú stránku) | pozrieť, čo ÚPVS vracia, napr. FIX: `curl -sk --resolve usr.upvsfixnew.gov.sk:443:172.17.0.1 https://usr.upvsfixnew.gov.sk/ \| grep -o '<title>[^<]*'`; pri odstávke čakať |
| `✗ upvs…: fail sts:certificate` | STS certifikát v `security_*/sts` vypršal (alebo vyprší do 2 mesiacov: `warn`) | nový certifikát a registrácia na ÚPVS ([certifikaty.md](certifikaty.md)) |
| `✗ ipsec  Restarting …` | kontajner `ipsec` pri štarte padá | `docker compose logs --tail 30 ipsec`; potom `docker compose up -d --force-recreate ipsec` |
| `✗ IKE nie je ESTABLISHED` | tunel s NASES sa nenadviazal | v logu `ipsec`: `AUTHENTICATION_FAILED` = PSK alebo IKE identita; `NO_PROPOSAL_CHOSEN` = parametre tunela; bez odpovede = firewall (UDP 500, 4500) alebo NASES nemá našu IP |
| `✗ v jadre nie je IPsec policy` | `ipsec` nebeží alebo nenačítal konfiguráciu | ako pri reštartujúcom `ipsec` |
| `✗ bypass policy pre 100.0.0.0/8` | strongSwan s pluginom bypass-lan (image nezostavený z `ipsec/Dockerfile`) | `docker compose build --no-cache ipsec && docker compose up -d ipsec` |
| `✗ verejný 443 (haproxy)` | port 443 drží iná služba (napr. systémový HAProxy alebo nginx) | `ss -ltnp \| grep ':443 '`, systémovú službu vypnúť |
| `✗ 8443 je otvorený do internetu` | v `docker-compose.yml` sa zmenilo `127.0.0.1:8443:443` | vrátiť a `docker compose up -d nginx-proxy` |
| `✗ jej kontajnery ešte existujú` | synchronizácia eForm sa vypla (`COMPOSE_PROFILES`), bežiace kontajnery tým nezaniknú | `docker compose rm -sf clock_staging worker_staging` |
| `✗ …: ÚPVS posiela certifikát, ktorý nie je v upvs_….truststore` | ÚPVS vymenil TLS certifikát služby | pridať nový do truststoru ([certifikaty.md](certifikaty.md)) a reštartovať `web_*` |
| `! …:443 vyprší … (o N dní)` pri ÚPVS | blíži sa koniec platnosti certifikátu ÚPVS; ÚPVS ho vymení | sledovať správy NASES; po výmene pridať nový certifikát do truststoru |
| `✗ …: nginx-proxy nemá certifikát pre túto doménu` alebo krátka platnosť HTTPS | Let's Encrypt neobnovil certifikát (DNS, port 80) | `docker compose logs --tail 50 nginx-proxy-acme` |
| služba nie je `Up` | služba padla alebo sa reštartuje | `docker compose logs --tail 50 <služba>` |
