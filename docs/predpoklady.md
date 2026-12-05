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
- **Firewall** (aj u poskytovateľa VPS): TCP 80 a 443, UDP 500 a 4500 (IPsec; keď je niektorá strana za NAT-om,
  ide všetko cez UDP 4500, inak treba aj protokol ESP), UDP 51820 (WireGuard). Na hoste s `ufw` povoliť 443/tcp,
  500/udp a 4500/udp (prípadne ESP) ručne, lebo HAProxy a IPsec sú v host network; porty 80 a 51820 otvára
  Docker sám.

  IPsec stačí povoliť len z VPN gateway NASES (`GOVNET_PEER`): na porty 500 a 4500 inak chodia skenery z internetu
  (v logu `ipsec` ako odmietnuté IKEv1 `ID_PROT` a `header verification failed`; neškodné, ale zbytočné).
  Najjednoduchšie vo firewalle poskytovateľa VPS (prežije aj preinštalovanie), alebo na hoste:

  ```sh
  ufw allow proto udp from <GOVNET_PEER> to any port 500,4500
  ```
