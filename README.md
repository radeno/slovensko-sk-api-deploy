# slovensko-sk-api-deploy

[slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api) (free alebo premium) pre ÚPVS **FIX** (staging) a
**PROD** (production) so všetkým, čo potrebuje okolo seba: IPsec tunel do GovNetu, HAProxy, HTTPS s Let's Encrypt
a WireGuard VPN na prácu s FIX. Host potrebuje len Docker; všetko ostatné je v `docker-compose.yml`.

- **V gite** je všetko, čo je na každom serveri rovnaké.
- **Mimo gitu** sú hodnoty tohto nasadenia: adresy a PSK tunela od NASES, domény, certifikáty, keys
  ([Súbory mimo gitu](#súbory-mimo-gitu)).

Nasadenie na nový server: [Nasadenie](#nasadenie-na-nový-server). Súbory mimo gitu vytvorí `bin/setup` (opýta sa na
verziu API, hodnoty od NASES a ostatné), kontrola bežiaceho servera: `bin/check`.

**Free alebo premium:** nastavenie (premenné, bezpečnostné súbory, synchronizácia eForm) je rovnaké, líši sa len image
(`API_IMAGE` v `.env`). Premium pridáva ďalšie API (podpisovanie CEP, CUET, MDURZ, CUD, USR); jeho image je súkromný,
treba predplatné slovensko.digital a `docker login ghcr.io` ([Predpoklady](#predpoklady-na-serveri)).

## Ako to funguje

```
internet :443 ─► haproxy (public_https, len TCP) ─► 127.0.0.1:8443 nginx-proxy (Let's Encrypt) ─► web_staging / web_production
internet :80  ─► nginx-proxy (Let's Encrypt, redirect na HTTPS)

web_* ─► eschranka/uir/usr/iamwse.* = host-gateway (172.17.0.1)
      ─► haproxy (upvs, podľa SNI) ─► UPVS_{FIX,PROD}_* zo zdroja UPVS_FIX_SOURCE / UPVS_PROD_SOURCE
      ─► ipsec (strongSwan) ─► NASES GovNet ─► ÚPVS
```

| Služba | Network | Čo robí |
| --- | --- | --- |
| `ipsec` | host | IPsec tunel do GovNetu; interface `dummy0` so source IP pre FIX a PROD |
| `haproxy` | host | verejný 443 → nginx-proxy; spojenia kontajnerov na ÚPVS podľa SNI cez tunel, bez TLS termination |
| `nginx-proxy`, `nginx-proxy-acme` | compose | HTTPS a certifikáty Let's Encrypt pre domény z `.env` |
| `web_staging`, `web_production` | compose | slovensko-sk-api pre FIX a PROD |
| `clock_staging`, `worker_staging` | compose | denná synchronizácia eForm vzorov (o 5:00), potrebná pre `/api/eform/validate` |
| `postgres*`, `redis_*` | compose | dáta API (vzory eFormulárov, job queue) |
| `wireguard` | compose | VPN pre ľudí, ktorí pracujú na FIX (FIX púšťa len IP tohto servera) |

`ipsec` a `haproxy` bežia v host network: tunel je v jadre hosta a HAProxy musí odosielať zo source IP,
ktoré pridelil NASES. Port 443 aj ÚPVS frontend (`172.17.0.1:443/7017/8581`) má jedno HAProxy, preto nginx-proxy
počúva len na `127.0.0.1:8443`.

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

**Mení sa (mimo gitu, podľa nasadenia):** pozri tabuľku nižšie a vzory `.env.example`, `.env_staging.example`,
`.env_production.example` (každá hodnota má komentár, odkiaľ ju vziať).

## Súbory mimo gitu

| Súbor | Obsah | Odkiaľ | Mení sa |
| --- | --- | --- | --- |
| `.env` | image API (free/premium), domény, e-mail pre Let's Encrypt, adresy tunela a služieb ÚPVS | [Od NASES](#od-nases-tunel-do-govnetu), DNS | nový server (IP), nový tunel |
| `secrets/govnet_psk` | PSK tunela (jeden riadok, `chmod 600`) | [Od NASES](#od-nases-tunel-do-govnetu) | nový tunel |
| `.env_staging`, `.env_production` | nastavenia API: `SECRET_KEY_BASE`, salt pre heslá, subjekty STS | [Nastavenia API](#nastavenia-api-env_staging-env_production) | takmer nikdy; pri presune sa kopírujú |
| `security_staging/`, `security_production/` | keystore STS, truststore ÚPVS, keys tokenov | [Certifikáty a keys](#certifikáty-a-keys-security_) | pri renewal certifikátov |
| `wireguard/` | keys servera a klientov VPN, QR kódy | [WireGuard](#wireguard) | pri pridaní klienta |

Pri presune na iný server sa **všetky** tieto súbory len prenesú (`bin/backup`, `bin/restore`); nové údaje treba len
od NASES (tunel pre novú IP).

### Od NASES: tunel do GovNetu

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

### Nastavenia API (`.env_staging`, `.env_production`)

Premenné opisuje [INSTALL.md slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md#premenné-prostredia);
vzory s komentármi sú v `.env_*.example`.

- `SECRET_KEY_BASE`: pri presune skopírovať; nový (`openssl rand -hex 64`) len pri úplne novej inštalácii.
- `UPVS_KS_SALT`, `UPVS_PK_SALT`: salt pre heslá keystorov na PROD (heslo = hex SHA1 z `{salt}:{sub}`). Patria ku
  keystorom v `security_production/sts`; **nikdy nové**, len kopírovať spolu s nimi. Na FIX je heslo `password`.
- `STS_HEALTH_SUBJECT`, `SSO_PROXY_SUBJECT`, `EFORM_SYNC_SUBJECT`: `{sub}` = názov keystoru
  `security_*/sts/{sub}_{fix|prod}.keystore`. `EFORM_SYNC_SUBJECT` (len staging) zapína synchronizáciu eForm.

### Certifikáty a keys (`security_*/`)

Štruktúra (podľa [INSTALL.md](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md#bezpečnostné-súbory)):

| Súbor | Čo to je | Ako vzniká |
| --- | --- | --- |
| `api_token_{staging,production}.public.pem` | public key na overenie API tokenov | private key má aplikácia, ktorá API volá a tokeny podpisuje |
| `obo_token_{staging,production}.private.pem` | private key OBO tokenov (prihlásenie cez proxy) | `openssl genrsa`; len kopírovať |
| `sts/{sub}_{fix,prod}.keystore` | STS certifikát technického účtu na ÚPVS | `keytool -genkeypair …` a registrácia na portáli ÚPVS (INSTALL.md, časť 4) |
| `tls/upvs_{fix,prod}.truststore` | TLS certifikáty ÚPVS, ktorým API verí (heslo `password`) | certifikáty zo služieb ÚPVS, `keytool -importcert` |

Platnosť certifikátov:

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

### WireGuard

Keys a QR kódy sú v `wireguard/` (vytvorí ich image pri prvom štarte, ak adresár nie je). QR kód klienta:
`docker compose exec wireguard /app/show-peer 1`. Ďalší klient: `PEERS: 2` v `docker-compose.yml` a
`docker compose up -d wireguard` (existujúci klient zostane).

Pri presune servera **skopírovať `wireguard/` pred prvým `docker compose up`**: inak Docker vytvorí prázdny adresár
a image vygeneruje nové keys (klienti by museli znova naskenovať QR kód). `LOG_CONFS: "true"` vypisuje
konfiguráciu klienta vrátane private key do logu: logy WireGuardu nikam neposielať.

## Predpoklady na serveri

Všetko beží v Dockeri; na hoste treba len toto:

- **Prihlásenie cez SSH len cez SSH key** (`PasswordAuthentication no` v `/etc/ssh/sshd_config`) a SSH key na počítači
  chránený heslom (passphrase). To je podstatné; root alebo vlastný používateľ je druhoradé: Docker je fakticky root, takže kto
  ovláda `sudo` alebo Docker, ovláda server.
  Odporúčaný je používateľ so `sudo` **s heslom** (ukradnutý SSH key potom nestačí) a pri viacerých správcoch každý
  s vlastným účtom. VPS images ho často vytvárajú samy (OVH: `ubuntu`, `debian`, zvyčajne s `sudo` bez hesla:
  `sudo passwd <používateľ>` a v `/etc/sudoers.d/` zmazať `NOPASSWD`). Ak sa VPS image prihlasuje ako root (napr.
  Hetzner Cloud):

  ```sh
  adduser deploy && usermod -aG sudo deploy        # Debian, Ubuntu
  # Alpine: apk add sudo && adduser deploy && addgroup deploy wheel && echo '%wheel ALL=(ALL) ALL' > /etc/sudoers.d/wheel
  install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
  install -m 600 -o deploy -g deploy /root/.ssh/authorized_keys /home/deploy/.ssh/
  # po overení prihlásenia ako deploy v druhom okne: PermitRootLogin no, systemctl reload ssh (Alpine: rc-service sshd reload)
  ```

  Do skupiny `docker` ho nepridávať (to je root bez hesla). `bin/*` sa samy spustia cez `sudo` (alebo `doas`), ak
  nebežia ako root; ostatné príkazy na serveri cez `sudo -i` alebo `sudo …`.
- **VPS s vlastným jadrom** (KVM a pod.), nie OpenVZ/LXC kontajner: IPsec a WireGuard bežia v jadre hosta.
- **Verejná IPv4 priamo na interface servera** (`ip -4 addr` ju ukáže), nie za NAT ako v AWS, GCP či Azure: tunel do
  GovNetu sa nadväzuje z nej. Bežný VPS (OVH, Hetzner a pod.) to spĺňa.
- **Docker Engine s pluginom compose**, bez neho sa nespustí nič:

  ```sh
  # Ubuntu, Debian: oficiálny skript Dockeru (docker-ce, plugin compose, štart po zapnutí servera)
  curl -fsSL https://get.docker.com | sh
  # Alpine
  apk add docker docker-cli-compose && rc-update add docker default && service docker start

  docker compose version     # kontrola
  ```

  Ručná inštalácia z repozitára Dockeru: [docs.docker.com/engine/install](https://docs.docker.com/engine/install/).
- **Len premium:** prístup k image `premium-slovensko-sk-api` (predplatné slovensko.digital) a prihlásenie
  `sudo docker login ghcr.io` (používateľ GitHubu, [token](https://github.com/settings/tokens) s oprávnením
  `read:packages`; uloží sa rootovi, ktorý spúšťa `docker compose`). `bin/setup` overí, či sa image dá stiahnuť,
  a ak nie, ponúkne prihlásenie. Free image je verejný.
- **Nástroje:** `git` na repo; `curl`, `python3` a `ss` pre `bin/check`. Minimálne VPS images ich nemusia mať:
  `apt install -y git curl python3 iproute2`, na Alpine `apk add git curl python3 iproute2`.
- **Firewall** (aj u poskytovateľa VPS): TCP 80 a 443, UDP 500 a 4500 (IPsec; keď je niektorá strana za NAT-om,
  ide všetko cez UDP 4500, inak treba aj protokol ESP), UDP 51820 (WireGuard). Na hoste s `ufw` povoliť 443/tcp,
  500/udp a 4500/udp (prípadne ESP) ručne, lebo HAProxy a IPsec sú v host network; porty 80 a 51820 otvára
  Docker sám.

## Nasadenie na nový server

Nový server aj preinštalovanie toho istého (napr. na novší Linux) idú rovnako; líšia sa len tým, či sa mení IP.

1. **NASES** (len pri novej IP): nový tunel pre verejnú IP nového servera a povolenie tej IP na FIX
   ([Od NASES](#od-nases-tunel-do-govnetu)). Bez toho ÚPVS nepôjde. Pri tej istej IP sa u NASES nič nemení.
2. **Záloha** (ak už nejaký server beží): `bin/backup` na ňom a archív skopírovať preč
   ([Záloha a obnova](#záloha-a-obnova)). Pri preinštalovaní **pred** preinštalovaním.
3. **Server:** Linux podľa [Predpoklady na serveri](#predpoklady-na-serveri): Docker, nástroje, firewall. Nič iné
   netreba: žiadny systémový HAProxy ani strongSwan.
4. **Repo** (ako váš používateľ, napr. do domovského adresára):
   `git clone https://github.com/radeno/slovensko-sk-api-deploy.git && cd slovensko-sk-api-deploy`
5. **Obnova alebo nová inštalácia:**
   - so zálohou: `bin/restore <archív>`: vráti súbory, volumes a databázy, spustí `bin/setup` a potom všetko
     spustí a skontroluje (`bin/check`);
   - bez zálohy: **`bin/setup`**, potom príkazy, ktoré vypíše (`build`, `db:create db:migrate`, `up -d`, `bin/check`).
     Vzory eForm stiahne synchronizácia (o 5:00, alebo hneď: `docker compose exec clock_staging bundle exec rake
     eform:sync`; prvá trvá hodiny, ÚPVS má tisíce vzorov).

   `bin/setup` sa pýta na verziu API, domény, e-mail, hodnoty tunela a adresy ÚPVS od NASES (súčasné ponúkne, Enter ich
   nechá; pri novej IP sa zadajú nové), PSK zadáva skryto, chýbajúce `.env_staging`/`.env_production` vytvorí
   (`SECRET_KEY_BASE` a salt pri novej inštalácii vygeneruje), existujúce len skontroluje. Nakoniec overí súbory
   v `security_*`, DNS, systémový HAProxy/strongSwan, `docker compose config` a dostupnosť image. Nič nespúšťa
   a dá sa pustiť znova; zmenený súbor najprv uloží ako `súbor.<čas>.bak`.
6. **DNS** (len pri novej IP): `STAGING_HOST`, `PRODUCTION_HOST` a `WIREGUARD_HOST` na novú IP (Let's Encrypt
   overuje cez port 80).
7. **Starý server** (pri novej IP): vypnúť až po `bin/check` OK na novom (`docker compose down`).

## Záloha a obnova

`bin/backup` zbalí do `backups/<projekt>-<dátum>.tar.gz` všetko, čo nie je v gite a dalo by sa získať len znova
a pomaly:

| Čo | Prečo |
| --- | --- |
| súbory mimo gitu (`.env*`, `secrets/`, `security_*/`, `wireguard/`) | bez nich nič nebeží; klienti WireGuardu ostanú s tým istým QR kódom |
| volumes `nginx_certs`, `nginx_acme` | účet a certifikáty Let's Encrypt (inak sa vydávajú nanovo) |
| dump oboch databáz | stiahnuté vzory eForm; bez nich prvá synchronizácia trvá hodiny (`bin/backup --no-db` ich vynechá) |

Redis (len job queue) a logy sa nezálohujú. **Archív obsahuje PSK, keys a salt:** po skopírovaní ho zo servera zmazať
a uchovávať ako heslo.

`bin/restore <archív> [--no-start]` na čistom serveri: vráti súbory, spustí `bin/setup` (doplní, čo v staršom `.env`
chýba, pri premium ponúkne `docker login ghcr.io`), obnoví volumes a databázy, potom `build`, `db:create db:migrate`
(migrácie novšieho image), `up -d` a `bin/check`. Čo už na serveri je (súbor, volume, databáza), nechá tak;
`--no-start` skončí pred spustením a vypíše zvyšné príkazy.

Preinštalovanie VPS s tou istou IP:

```sh
# 1. starý systém, v adresári projektu
sudo bin/backup
# 2. na vlastnom počítači: archív stiahnuť (príkaz vypíše bin/backup; archív patrí vášmu používateľovi) a skontrolovať SHA-256
scp <používateľ>@<IP>:<adresár>/backups/<archív>.tar.gz .
# 3. preinštalovať VPS; Predpoklady na serveri (Docker, nástroje, firewall); git clone; archív späť na server
ssh-keygen -R <IP>     # na počítači: nový systém má nový SSH host key
# 4. nový systém, v adresári projektu
sudo bin/restore <archív>.tar.gz
```

Výpadok trvá od vypnutia starého systému po `bin/check` OK na novom; DNS ani NASES sa nemenia.

## Prevádzka

Na serveri v adresári projektu, ako root (`sudo -i`, alebo `sudo` pred každým príkazom):

| Čo | Ako |
| --- | --- |
| kontrola | `bin/check` (služby, porty, `/health` oboch prostredí, tunel) |
| záloha | `bin/backup` ([Záloha a obnova](#záloha-a-obnova)) |
| logy | `docker compose logs --since 1h <služba>` |
| tunel | `docker compose exec ipsec swanctl --list-sas` (ESTABLISHED, INSTALLED) |
| synchronizácia eForm hneď | `docker compose exec clock_staging bundle exec rake eform:sync` |
| nová verzia API | `docker compose pull web_staging web_production clock_staging worker_staging && docker compose up -d` (najprv staging, potom `bin/check`) |
| reštart servera | všetko nabehne samo (`restart: unless-stopped`) |

`docker compose up -d` vytvorí nanovo len služby, ktorým sa zmenila konfigurácia alebo image; databázy, certifikáty
Let's Encrypt a dáta sú vo volumes projektu `slovensko-sk-api` a zostávajú.

## Testy

`test/run` otestuje skripty z `bin/` v kontajneroch; na počítači treba len Docker a git (macOS aj Linux). Testuje
pracovnú kópiu vrátane necommitnutých zmien, nikdy súbory mimo gitu. To isté spúšťa GitHub Actions pri každom pushi.

| Skupina | Čo overí |
| --- | --- |
| `lint` | shellcheck všetkých skriptov |
| `setup` | `bin/setup` na Ubuntu, Debiane a Alpine (dash, busybox): nová inštalácia, odmietnutie chybných hodnôt, výpočet source IP, presné uloženie PSK a salt so špeciálnymi znakmi, práva súborov, opätovné spustenie bez zmeny, zálohy, doplnenie chýbajúcich hodnôt, chyba bez Dockeru a bez roota |
| `tty` | skutočný terminál: secrets sa nezobrazujú, PSK dvakrát, odpoveď „áno“ |
| `compose` | so skutočným Dockerom: `docker compose config`, image z `.env`, adresy ÚPVS pre HAProxy a IPsec, `haproxy -c` |
| `backup` | `bin/backup` a `bin/restore` so skutočnými databázami a volumes (vlastný projekt, na konci sa zmaže) |

```sh
test/run                                   # všetko
test/run setup tty                         # vybrané skupiny
DISTROS="ubuntu:24.04 alpine:3.22" test/run setup
```

## Licencia

[MIT](LICENSE). slovensko-sk-api a jeho images majú vlastnú licenciu (slovensko.digital).
