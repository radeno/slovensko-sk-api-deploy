# Záloha a obnova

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
