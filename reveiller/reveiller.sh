#!/usr/bin/env bash
# Réveille des préproductions endormies et attend que chacune réponde pour de vrai.
#   DELAI=300 bash reveiller.sh https://app-a.exemple/sante https://app-b.exemple/api/health
# Les adresses se réveillent toutes ensemble. Une adresse peut porter le code attendu : https://app/sante|204 (200 à 399 sinon).
# Sorties : 0 toutes debout ; 1 une app ne répond pas comme attendu dans le délai ; 2 non abouti (appel sans adresse, adresse illisible).
set -uo pipefail
DELAI="${DELAI:-300}"; [[ "$DELAI" =~ ^[0-9]+$ ]] || { echo "NON ABOUTI : délai « $DELAI » illisible"; exit 2; }
[ $# -gt 0 ] || { echo "NON ABOUTI : aucune adresse"; exit 2; }
for a in "$@"; do [[ "$a" =~ ^https?://[^[:space:]\|]+(\|[1-5][0-9][0-9])?$ ]] || { echo "NON ABOUTI : adresse illisible « $a »"; exit 2; }; done
une() {
  local url="${1%%|*}" voulu="" debut=$SECONDS reste code=000 rep corps
  [ "$1" = "$url" ] || voulu="${1##*|}"
  while reste=$((DELAI - (SECONDS - debut))); [ "$reste" -gt 0 ]; do
    rep="$(curl -sS -m "$reste" -H 'Cache-Control: no-cache' -A reveiller -w '\n%{http_code}' "$url" 2>/dev/null)"; code="${rep##*$'\n'}"; corps="${rep%$'\n'*}"
    # « endormie » est la réponse faite aux sondes à la place de l'app : elle ne prouve pas que l'app est debout.
    if [ "$corps" != endormie ] && { [ -n "$voulu" ] && [ "$code" = "$voulu" ] || { [ -z "$voulu" ] && [ "$code" -ge 200 ] && [ "$code" -lt 400 ]; }; }; then
      echo "debout   $url en $((SECONDS - debut)) s ($code)"; return 0; fi
    sleep 3
  done
  echo "MUETTE   $url : dernière réponse ${code/000/aucune} après $((SECONDS - debut)) s"; return 1
}
p=(); for a in "$@"; do une "$a" & p+=($!); done
r=0; for x in "${p[@]}"; do wait "$x" || r=1; done
[ $r = 0 ] || echo "::error::une préproduction ne s'est pas réveillée : la batterie échouerait pour cette raison, pas à cause du code testé"
exit $r
