# Predpoklady na serveri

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
- **Firewall** (najlepšie u poskytovateľa VPS, prežije aj preinštalovanie). Prichádzajúce spojenia stačí povoliť takto:

  | Port | Na čo | Odkiaľ |
  | --- | --- | --- |
  | TCP 22 | SSH | len z IP správcov, ak sa dá |
  | TCP 80 | Let's Encrypt (overenie domény), redirect na HTTPS | odkiaľkoľvek |
  | TCP 443 | HTTPS API (FIX aj PROD) | odkiaľkoľvek, alebo len z aplikácií, ktoré API volajú |
  | UDP 500, 4500 | IPsec tunel do GovNetu | len z VPN gateway NASES (`GOVNET_PEER`) |
  | UDP 51820 | WireGuard VPN na prácu s FIX | odkiaľkoľvek (klienti majú rôzne IP) |

  Protokol ESP netreba, ak je niektorá strana za NAT-om a tunel ide cez UDP 4500 (`swanctl --list-sas` ukazuje
  `TUNNEL-in-UDP`); inak ho povoliť z `GOVNET_PEER`.

  **Neotvárať** (zvonka nie sú dostupné, firewall je druhá poistka): 8443 (nginx-proxy, len `127.0.0.1`), 7017 a 8581
  (HAProxy pre kontajnery, len `172.17.0.1`), 3000, 5432, 6379 (API, PostgreSQL, Redis, len vnútri Dockeru).

  Odchádzajúce spojenia môžu ostať povolené. Ak ich obmedzujete: UDP 500 a 4500 na `GOVNET_PEER`, TCP 443 na registre
  images (ghcr.io, Docker Hub) a Let's Encrypt, DNS.

  **`ufw` na hoste:** porty publikované Dockerom (80, 51820) idú mimo `ufw`; HAProxy (443) a IPsec (500, 4500) bežia
  v host network, preto ich treba v `ufw` povoliť:

  ```sh
  ufw allow 22/tcp
  ufw allow 443/tcp
  ufw allow proto udp from <GOVNET_PEER> to any port 500,4500
  ```

  Na porty 500 a 4500 bez obmedzenia chodia skenery z internetu (v logu `ipsec` ako odmietnuté IKEv1 `ID_PROT`
  a `header verification failed`): neškodné, ale zbytočné.
