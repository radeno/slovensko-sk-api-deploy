# Konfigurácia

`ipsec` a `haproxy` bežia v host network: tunel je v jadre hosta a HAProxy musí odosielať zo source IP, ktoré pridelil
NASES (sú na interface `dummy0`, vytvára ho kontajner `ipsec`). Port 443 aj ÚPVS frontend (`172.17.0.1:443/7017/8581`)
má jedno HAProxy, preto nginx-proxy počúva len na `127.0.0.1:8443`. HAProxy neukončuje TLS (len TCP podľa SNI).

## Ukážka `bin/setup`

Nová inštalácia s príkladovými hodnotami: pri každej hodnote od NASES je záložka a pole z ich XLS, source IP ponúkne
dopočítané, PSK a `SECRET_KEY_BASE` sa pri písaní nezobrazujú. Pri opätovnom spustení ponúkne súčasné hodnoty
(Enter ich nechá) a existujúce `.env_staging`/`.env_production` len skontroluje.

<details>
<summary>Celý výstup</summary>

```
slovensko-sk-api-deploy: súbory mimo gitu (docs/konfiguracia.md).
Enter nechá hodnotu v [zátvorkách], - nechá hodnotu prázdnu.

== .env: slovensko-sk-api, domény a tunel do GovNetu
slovensko-sk-api: free (verejný image) alebo premium (predplatné slovensko.digital): free
API pre ÚPVS FIX (staging), doména: upvs-fix.example.sk
API pre ÚPVS PROD (production), doména: upvs.example.sk
WireGuard VPN, doména (alebo IP) tohto servera: vpn.example.sk
E-mail pre Let's Encrypt (upozornenia na koniec platnosti): admin@example.sk
Synchronizácia eForm na FIX (clock_staging, worker_staging; treba ju len pre formuláre)? [a/N]: a
Od NASES (XLS k IPsec tunelu; docs/konfiguracia.md):
Verejná IPv4 tohto servera (NASES: záložka „IPsec LAN to LAN“, „Remote VPN gateway IP address ( ES site )“): 203.0.113.10
VPN gateway NASES (NASES: záložka „IPsec LAN to LAN“): 198.51.100.20
IKE identita VPN gateway NASES (NASES: záložka „IPsec LAN to LAN“): 100.80.0.1
Náš subnet (NASES: záložka „Základné údaje“, „Pridelený koordinovaný rozsah pre služby v tuneloch ES“): 100.66.0.128/28
Source IP pre FIX, 5. adresa subnetu (NASES: záložka „Integračné a aplikačné endpointy“, „Rozhranie ES TunelIP“, FIX) [100.66.0.133]: 
Source IP pre PROD, 10. adresa subnetu (NASES: „Rozhranie ES TunelIP“, PROD) [100.66.0.138]: 
ÚPVS za tunelom (NASES: záložka „Integračné a aplikačné endpointy“, riadky podľa služby):
ÚPVS subnet na druhej strane tunela (NASES: záložka „IPsec LAN to LAN“): 100.64.0.0/24
  FIX IAM, STS 8581 a WS 7017 (NASES: „IAM-STS“): 100.64.0.11
  FIX eSchránka (NASES: „schranka - EKR“): 100.64.0.12
  FIX UIR (NASES: „UIR (URP, URZ - BPM)“): 100.64.0.13
  FIX USR (NASES: „USR (SB-Ext. Zbernica)“): 100.64.0.14
  PROD IAM, STS 8581 a WS 7017 (NASES: „IAM-STS“): 100.64.0.21
  PROD eSchránka (NASES: „schranka - EKR“): 100.64.0.22
  PROD UIR (NASES: „UIR (URP, URZ - BPM)“): 100.64.0.23
  PROD USR (NASES: „USR (SB-Ext. Zbernica)“): 100.64.0.24
  .env: zapísaný

== secrets/govnet_psk: pre-shared key (PSK) tunela (NASES ho pošle zvlášť)
  PSK: 
  PSK znova: 
  secrets/govnet_psk: zapísaný

== .env_staging: slovensko-sk-api pre ÚPVS FIX
  keystory STS v security_staging/sts: ico-00000000
  SECRET_KEY_BASE (pri presune servera zo starého .env_staging; Enter = nový, len pri novej inštalácii): 
  SECRET_KEY_BASE: vygenerovaný
  STS_HEALTH_SUBJECT, {sub} keystoru, ktorý kontroluje /health [ico-00000000]: 
  SSO_PROXY_SUBJECT, {sub} pre prihlásenie cez proxy (prázdne = nepoužíva sa): 
  EFORM_SYNC_SUBJECT, {sub} pre dennú synchronizáciu eForm [ico-00000000]: 
  .env_staging: zapísaný

== .env_production: slovensko-sk-api pre ÚPVS PROD
  SECRET_KEY_BASE (pri presune servera zo starého .env_production; Enter = nový, len pri novej inštalácii): 
  SECRET_KEY_BASE: vygenerovaný
  V security_production/sts ešte nie sú keystory: vygenerované nové salt. Heslá nového keystoru pre {sub}:
    hex SHA1 z {UPVS_KS_SALT}:{sub} a {UPVS_PK_SALT}:{sub} (INSTALL.md slovensko-sk-api)
  STS_HEALTH_SUBJECT, {sub} keystoru, ktorý kontroluje /health: 
  SSO_PROXY_SUBJECT, {sub} pre prihlásenie cez proxy (prázdne = nepoužíva sa): 
  .env_production: zapísaný

== Práva súborov mimo gitu
  security_staging/: odobrané práva pre skupinu a ostatných
  security_production/: odobrané práva pre skupinu a ostatných

== Certifikáty a keys (docs/certifikaty.md)
  ok  security_staging/api_token_staging.public.pem
  ok  security_staging/tls/upvs_fix.truststore
  ok  security_staging/sts/ico-00000000_fix.keystore
  -   security_staging/obo_token_staging.private.pem nie je (treba len pre prihlásenie cez proxy)
  ok  security_production/api_token_production.public.pem
  ok  security_production/tls/upvs_prod.truststore
  -   security_production/obo_token_production.private.pem nie je (treba len pre prihlásenie cez proxy)

== WireGuard
  wireguard/ je prázdny: prvý štart vygeneruje nové keys a QR kód pre klienta.
  Presúvate server? Najprv skopírujte wireguard/ zo starého, až potom docker compose up.

== Tento server
  ok  DNS upvs-fix.example.sk -> 203.0.113.10
  ok  DNS upvs.example.sk -> 203.0.113.10
  ok  DNS vpn.example.sk -> 203.0.113.10
  ok  docker compose config
  ok  image ghcr.io/slovensko-digital/slovensko-sk-api:latest sa dá stiahnuť

== Ďalej
  docker compose build
  docker compose run --rm web_staging bundle exec rails db:create db:migrate
  docker compose run --rm web_production bundle exec rails db:create db:migrate
  docker compose up -d && bin/check
Žiadne problémy.
```

</details>

## Čo je napevno a čo sa mení

**Napevno (v gite, rovnaké pre každý server):**

| Čo | Kde |
| --- | --- |
| smerovanie na služby ÚPVS podľa SNI (mená a porty IAM, eSchránka, UIR, USR pre FIX a PROD) | `haproxy/haproxy.cfg` |
| parametre tunela (IKEv2, AES-256, SHA-512, ECP-521, lifetime a rekey, DPD) | `ipsec/entrypoint.sh` |
| strongSwan bez `bypass-lan` a bez tabuľky 220 (inak by spojenia na ÚPVS obišli tunel) | `ipsec/Dockerfile` |
| porty, images, log rotation (3 × 10 MB), reštart po zapnutí servera | `docker-compose.yml` |
| nastavenie nginx (request do 128 MB, headers) | `docker/nginx_proxy_settings.conf` |
| nastavenie WireGuard (subnet `10.13.13.0`, 1 klient, celá prevádzka cez VPN) | `docker-compose.yml` |

**Mení sa (mimo gitu, podľa nasadenia):** pozri [Súbory mimo gitu](#súbory-mimo-gitu) a vzory `.env.example`, `.env_staging.example`,
`.env_production.example` (každá hodnota má komentár, odkiaľ ju vziať).

## Súbory mimo gitu

| Súbor | Obsah | Odkiaľ | Mení sa |
| --- | --- | --- | --- |
| `.env` | image API (free/premium), domény, e-mail pre Let's Encrypt, adresy tunela a služieb ÚPVS | [Od NASES](#od-nases-tunel-do-govnetu), DNS | nový server (IP), nový tunel |
| `secrets/govnet_psk` | PSK tunela (jeden riadok, `chmod 600`) | [Od NASES](#od-nases-tunel-do-govnetu) | nový tunel |
| `.env_staging`, `.env_production` | nastavenia API: `SECRET_KEY_BASE`, salt pre heslá, subjekty STS | [Nastavenia API](#nastavenia-api-env_staging-env_production) | takmer nikdy; pri presune sa kopírujú |
| `security_staging/`, `security_production/` | keystore STS, truststore ÚPVS, keys tokenov | [Certifikáty a keys](certifikaty.md) | pri renewal certifikátov |
| `wireguard/` | keys servera a klientov VPN, QR kódy | [WireGuard](certifikaty.md#wireguard) | pri pridaní klienta |

Pri presune na iný server sa **všetky** tieto súbory len prenesú (`bin/backup`, `bin/restore`); nové údaje treba len
od NASES (tunel pre novú IP).

## Od NASES: tunel do GovNetu

Postup žiadosti je v [INSTALL.md slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md),
časť 3 (e-mail na `integracie@nases.gov.sk`, NASES pošle XLS na vyplnenie). Pre `.env`:

| Premenná | Čo to je | NASES: záložka → pole | Príklad |
| --- | --- | --- | --- |
| `GOVNET_LOCAL` | verejná IPv4 servera (do XLS ju píšeme my) | „IPsec LAN to LAN“ → „Remote VPN gateway IP address ( ES site )“ | `203.0.113.10` |
| `GOVNET_PEER` | VPN gateway NASES | „IPsec LAN to LAN“ | `198.51.100.20` |
| `GOVNET_PEER_ID` | IKE identita VPN gateway NASES | „IPsec LAN to LAN“ | `100.80.0.1` |
| `GOVNET_SUBNET` | náš subnet | „Základné údaje“ → „Pridelený koordinovaný rozsah pre služby v tuneloch ES“ | `100.66.0.128/28` |
| `UPVS_FIX_SOURCE` | source IP pre FIX, 5. adresa subnetu | „Integračné a aplikačné endpointy“ → „Rozhranie ES TunelIP“, FIX | `100.66.0.133` |
| `UPVS_PROD_SOURCE` | source IP pre PROD, 10. adresa subnetu | to isté, PROD | `100.66.0.138` |
| `GOVNET_REMOTE_SUBNET` | ÚPVS subnet na druhej strane tunela | „IPsec LAN to LAN“ | `100.64.0.0/24` |
| `UPVS_{FIX,PROD}_IAM` | IAM: STS (port 8581) a WS (7017) | „Integračné a aplikačné endpointy“ → riadok „IAM-STS“ | `100.64.0.11` |
| `UPVS_{FIX,PROD}_ESCHRANKA` | eSchránka | to isté → riadok „schranka - EKR“ | `100.64.0.12` |
| `UPVS_{FIX,PROD}_UIR` | UIR | to isté → riadok „UIR (URP, URZ - BPM)“ | `100.64.0.13` |
| `UPVS_{FIX,PROD}_USR` | USR | to isté → riadok „USR (SB-Ext. Zbernica)“ | `100.64.0.14` |
| `secrets/govnet_psk` | pre-shared key (PSK) | NASES ho oznámi zvlášť | — |

Adresy služieb ÚPVS sú rovnaké pre každého pripojeného, ale oznamuje ich NASES, preto nie sú v gite.

Názvy polí sú doslova podľa [INSTALL.md](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md);
kde je uvedená len záložka, presný názov poľa sa v XLS hľadá podľa významu (VPN gateway, IKE identita, subnet, IP adresa
služby).

V tom istom XLS (záložka „GUI Endpointy Test-Fix“ → „IP GW ES pre povolenie pristupu ku GUI rozhraniam“) je IP,
z ktorej sa dá otvoriť portál FIX: tiež `GOVNET_LOCAL`, preto
ľudia pracujú na FIX cez WireGuard tohto servera. **Nový server = nová IP = nový tunel aj nové povolenie FIX u NASES.**

## Nastavenia API (`.env_staging`, `.env_production`)

Premenné opisuje [INSTALL.md slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md#premenné-prostredia);
vzory s komentármi sú v `.env_*.example`.

- `SECRET_KEY_BASE`: pri presune skopírovať; nový (`openssl rand -hex 64`) len pri úplne novej inštalácii.
- `UPVS_KS_SALT`, `UPVS_PK_SALT`: salt pre heslá keystorov na PROD (heslo = hex SHA1 z `{salt}:{sub}`). Patria ku
  keystorom v `security_production/sts`; **nikdy nové**, len kopírovať spolu s nimi. Na FIX je heslo `password`.
- `STS_HEALTH_SUBJECT`, `SSO_PROXY_SUBJECT`, `EFORM_SYNC_SUBJECT`: `{sub}` = názov keystoru
  `security_*/sts/{sub}_{fix|prod}.keystore`. `EFORM_SYNC_SUBJECT` (len staging) je subjekt synchronizácie eForm;
  tá beží len s profilom `eform-sync` v `COMPOSE_PROFILES` (`.env`), lebo ju treba iba pre formuláre.
