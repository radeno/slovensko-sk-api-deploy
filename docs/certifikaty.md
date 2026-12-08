# Certifikáty, keys a WireGuard

Štruktúra (podľa [INSTALL.md](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md#bezpečnostné-súbory)):

| Súbor | Čo to je | Ako vzniká |
| --- | --- | --- |
| `api_token_{staging,production}.public.pem` | public key na overenie API tokenov | private key má aplikácia, ktorá API volá a tokeny podpisuje |
| `obo_token_{staging,production}.private.pem` | private key OBO tokenov (prihlásenie cez proxy) | `openssl genrsa`; len kopírovať |
| `sts/{sub}_{fix,prod}.keystore` | STS certifikát technického účtu na ÚPVS | `keytool -genkeypair …` a registrácia na portáli ÚPVS (INSTALL.md, časť 4) |
| `tls/upvs_{fix,prod}.truststore` | TLS certifikáty ÚPVS, ktorým API verí (heslo `password`) | certifikáty zo služieb ÚPVS, `keytool -importcert` |

Platnosť certifikátov ÚPVS a HTTPS a to, či certifikát každej služby ÚPVS je v truststore, kontroluje `bin/check`
(upozorní 60 dní a zlyhá 21 dní pred koncom). Ručne:

```sh
docker run --rm -v "$PWD/security_production:/s:ro" eclipse-temurin:21-jre sh -c \
  'for k in /s/tls/*.truststore /s/sts/*.keystore; do echo "== $k"; keytool -list -v -keystore "$k" -storepass password 2>/dev/null | grep -E "^Alias|^Valid|Platn"; done'
```

(Keystory na PROD majú heslo odvodené zo salt (`UPVS_KS_SALT`, `UPVS_PK_SALT`); `keytool` ich bez neho neotvorí, platnosť STS ukazuje aj `/health`,
`sts:certificate`.)

Obnova truststoru ÚPVS, keď ÚPVS vymení TLS certifikát (`/health` hlási chybu TLS): stiahnuť certifikát cez tunel
a pridať ho do truststoru (starý nechať, kým ho ÚPVS používa):

```sh
openssl s_client -connect 172.17.0.1:443 -servername eschranka1.slovensko.sk -showcerts </dev/null \
  | sed -ne '/-BEGIN CERTIFICATE-/,/-END CERTIFICATE-/p' > /tmp/upvs_prod.pem
docker run --rm -v "$PWD/security_production/tls:/t" -v /tmp/upvs_prod.pem:/c.pem:ro eclipse-temurin:21-jre \
  keytool -importcert -noprompt -alias upvs-$(date +%Y) -file /c.pem -keystore /t/upvs_prod.truststore -storepass password
docker compose restart web_production
```

## WireGuard

Keys a QR kódy sú v `wireguard/` (vytvorí ich image pri prvom štarte, ak adresár nie je). QR kód klienta:
`docker compose exec wireguard /app/show-peer 1`. Ďalší klient: `PEERS: 2` v `docker-compose.yml` a
`docker compose up -d wireguard` (existujúci klient zostane).

Pri presune servera **skopírovať `wireguard/` pred prvým `docker compose up`**: inak Docker vytvorí prázdny adresár
a image vygeneruje nové keys (klienti by museli znova naskenovať QR kód). `LOG_CONFS: "true"` vypisuje
konfiguráciu klienta vrátane private key do logu: logy WireGuardu nikam neposielať.
