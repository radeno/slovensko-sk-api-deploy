# Pomocné funkcie testov; načítavajú ich test/cases/*.sh v kontajneri.
fails=0
pass() { printf '  \342\234\223 %s\n' "$*"; }
fail() { printf '  \342\234\227 %s\n' "$*"; fails=$((fails + 1)); }
# check "popis" príkaz…: ✓ keď príkaz uspeje
check() { _d=$1; shift; if "$@"; then pass "$_d"; else fail "$_d"; fi; }
has() { grep -qF -- "$2" "$1"; }      # súbor obsahuje text
line() { grep -qxF -- "$2" "$1"; }    # súbor obsahuje presne tento riadok
count() { grep -cF -- "$2" "$1"; }    # koľko riadkov obsahuje text
mode() { [ "$(stat -c %a "$1")" = "$2" ]; }
answers() { printf '%s\n' "$@"; }
# Čerstvá kópia repa (z /src, len na čítanie) v /w
fresh() { rm -rf /w && cp -a /src /w && cd /w || exit 2; }
finish() {
  if [ "$fails" -eq 0 ]; then echo "  OK"; exit 0; fi
  echo "  zlyhaní: $fails"
  exit 1
}
