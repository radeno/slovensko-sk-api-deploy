# Testy

`test/run` otestuje skripty z `bin/` v kontajneroch; na počítači treba len Docker a git (macOS aj Linux). Testuje
pracovnú kópiu vrátane necommitnutých zmien, nikdy súbory mimo gitu. To isté spúšťa GitHub Actions pri každom pushi.

| Skupina | Čo overí |
| --- | --- |
| `lint` | shellcheck všetkých skriptov |
| `setup` | `bin/setup` na Ubuntu, Debiane a Alpine (dash, busybox): nová inštalácia, odmietnutie chybných hodnôt, výpočet source IP, presné uloženie PSK a salt so špeciálnymi znakmi, práva súborov, opätovné spustenie bez zmeny, zálohy, doplnenie chýbajúcich hodnôt, chyba bez Dockeru a bez roota |
| `tty` | skutočný terminál: secrets sa nezobrazujú, PSK dvakrát, odpoveď „áno“ |
| `compose` | so skutočným Dockerom: `docker compose config`, image z `.env`, adresy ÚPVS pre HAProxy a IPsec, `haproxy -c` |
| `ipsec` | image `ipsec` so skutočným strongSwanom (vlastný network namespace): načíta konfiguráciu a PSK, `dummy0` so source IP, IPsec policy bez bypass policy; nabehne znova aj po reštarte toho istého kontajnera (ako po reštarte servera) |
| `backup` | `bin/backup` a `bin/restore` so skutočnými databázami a volumes (vlastný projekt, na konci sa zmaže) |

```sh
test/run                                   # všetko
test/run setup tty                         # vybrané skupiny
DISTROS="ubuntu:24.04 alpine:3.22" test/run setup
```
