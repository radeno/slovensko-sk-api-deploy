# slovensko-sk-api-deploy

[slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api) (free alebo premium) pre ÚPVS **FIX**
(staging) a **PROD** (production) so všetkým, čo potrebuje okolo seba: IPsec tunel do GovNetu, HAProxy, HTTPS
s Let's Encrypt a WireGuard VPN na prácu s FIX. Host potrebuje len Docker; všetko ostatné je v `docker-compose.yml`.

V gite je všetko, čo je na každom serveri rovnaké. Hodnoty nasadenia (údaje od NASES, domény, certifikáty, keys)
sú mimo gitu: vytvorí ich `bin/setup`.

## Ako to funguje

```
internet :443 ─► haproxy (TCP) ─► 127.0.0.1:8443 nginx-proxy (Let's Encrypt) ─► web_staging / web_production
internet :80  ─► nginx-proxy (Let's Encrypt, redirect na HTTPS)

web_* ─► eschranka/uir/usr/iamwse.* = host-gateway (172.17.0.1)
      ─► haproxy (podľa SNI, zo source IP od NASES) ─► ipsec (strongSwan) ─► GovNet ─► ÚPVS
```

| Služba | Čo robí |
| --- | --- |
| `ipsec` | IPsec tunel do GovNetu (host network) |
| `haproxy` | verejný 443 → nginx-proxy; API → ÚPVS podľa SNI cez tunel (host network) |
| `nginx-proxy`, `nginx-proxy-acme` | HTTPS a certifikáty Let's Encrypt |
| `web_staging`, `web_production` | slovensko-sk-api pre FIX a PROD |
| `clock_staging`, `worker_staging` | denná synchronizácia eForm na FIX (o 5:00); voliteľné, len pre formuláre (profil `eform-sync`) |
| `postgres*`, `redis_*` | dáta API |
| `wireguard` | VPN pre prácu na FIX (FIX púšťa len IP servera) |

**Free alebo premium:** nastavuje sa rovnako, líši sa len image (`API_IMAGE`). Premium pridáva ďalšie API (CEP, CUET,
MDURZ, CUD, USR) a potrebuje predplatné slovensko.digital a `docker login ghcr.io`.

## Nasadenie

1. **NASES:** tunel pre verejnú IP servera a povolenie tej IP na FIX
   ([INSTALL.md slovensko-sk-api](https://github.com/slovensko-digital/slovensko-sk-api/blob/master/INSTALL.md), časť 3).
   Nová IP = nový tunel.
2. **Server** podľa [predpokladov](docs/predpoklady.md): Docker, SSH key, firewall.
3. `git clone https://github.com/radeno/slovensko-sk-api-deploy.git && cd slovensko-sk-api-deploy`
4. **Konfigurácia:**
   - nová inštalácia: `bin/setup` a príkazy, ktoré vypíše (`build`, `db:create db:migrate`, `up -d`, `bin/check`);
   - presun alebo preinštalovanie: `bin/backup` na starom, `bin/restore <archív>` na novom ([záloha](docs/zaloha.md));
     starý server vypnúť až po `bin/check` OK na novom.
5. **DNS** domén na IP servera (Let's Encrypt overuje cez port 80).

`bin/setup` sa pýta na hodnoty od NASES (pri každej je názov poľa z ich XLS), PSK zadáva skryto, nič nespúšťa a dá
sa pustiť znova. `bin/*` sa samy spustia cez `sudo`.

## Prevádzka

Na serveri v adresári projektu, ako root (`sudo -i`):

| Čo | Ako |
| --- | --- |
| kontrola | `bin/check` (služby, porty, `/health` oboch prostredí, tunel; [ukážka a riešenie problémov](docs/kontrola.md)) |
| záloha | `bin/backup` |
| logy | `docker compose logs --since 1h <služba>` |
| tunel | `docker compose exec ipsec swanctl --list-sas` |
| synchronizácia eForm hneď | `docker compose exec clock_staging bundle exec rake eform:sync` (len so zapnutou synchronizáciou) |
| zapnúť/vypnúť synchronizáciu eForm | `bin/setup` (otázka po e-maile); vypnutá: `docker compose rm -sf clock_staging worker_staging` |
| nová verzia API | `docker compose pull web_staging web_production && docker compose up -d` (synchronizácia má ten istý image) |

Reštart servera netreba riešiť: všetko nabehne samo. Dáta (databázy, certifikáty) sú vo volumes a `up -d` ich nemení.

## Dokumentácia

| | |
| --- | --- |
| [Predpoklady](docs/predpoklady.md) | používateľ a SSH, VPS, Docker, nástroje, firewall |
| [Konfigurácia](docs/konfiguracia.md) | ukážka `bin/setup`, čo je napevno, súbory mimo gitu, hodnoty od NASES, nastavenia API |
| [Kontrola](docs/kontrola.md) | `bin/check`: ukážka, čo kontroluje, časté problémy |
| [Certifikáty a WireGuard](docs/certifikaty.md) | `security_*`, platnosť a obnova, VPN klienti |
| [Záloha a obnova](docs/zaloha.md) | `bin/backup`, `bin/restore`, preinštalovanie |
| [Testy](docs/testy.md) | `test/run` a GitHub Actions |

## Licencia

[MIT](LICENSE). slovensko-sk-api a jeho images majú vlastnú licenciu (slovensko.digital).
