#!/usr/bin/env bash
# Sorties : 0 servi, 1 refus, 2 non abouti, 3 retour arrière fait. Aucun secret ici : le jeton est celui du checkout.
set -uo pipefail
# Identite git pour TOUT le script (commit, rebase de nouvelle tentative, revert) : aucune n est posee par actions/checkout.
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-veridian-deployer}" GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-deployer@veridian.site}"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-veridian-deployer}" GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-deployer@veridian.site}"
out() { [ -n "${GITHUB_OUTPUT:-}" ] && echo "$1=$2" >> "$GITHUB_OUTPUT"; }
fin() { echo "$1"; exit "$2"; }

[[ "$TAG" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$ && "$TAG" != latest ]] || fin "REFUS : tag invalide ($TAG)" 1
[ -f "$FICHIER" ] || fin "REFUS : $FICHIER absent" 1
[ -n "$SUBSTITUTIONS" ] || fin "REFUS : aucune substitution" 1

lire_version() {   # version servie aujourd'hui (vide si injoignable)
  [ -n "$URL_SANTE" ] || { echo ""; return; }
  curl -fsS --max-time 10 "$URL_SANTE" 2>/dev/null | python3 -c "import json,sys; print(json.load(sys.stdin).get('$CLE_VERSION',''))" 2>/dev/null || true
}
attendre() {       # attend que URL serve $1 ; 0 si oui
  local v="$1" i
  [ -n "$URL_SANTE" ] || return 0
  for i in $(seq 1 $(( DELAI * 4 ))); do
    [ "$(lire_version)" = "$v" ] && return 0
    sleep 15
  done
  return 1
}

VP="$(lire_version)"; out version_precedente "$VP"
echo "version servie avant : $VP"

# Substitutions : chaque regex doit matcher exactement une fois (sinon refus, rien n'est écrit).
python3 - "$FICHIER" "$TAG" "$SUBSTITUTIONS" <<'PY' || fin "REFUS : substitution non appliquée (voir ci-dessus)" 1
import re, sys
f, tag, regles = sys.argv[1], sys.argv[2], sys.argv[3]
txt = open(f, encoding="utf-8").read()
for r in [x for x in regles.split("\n") if x.strip()]:
    motif, _, rempl = r.partition("=>")
    rempl = rempl.replace("{TAG}", tag)
    n = len(re.findall(motif, txt, flags=re.M))
    if n != 1:
        print(f"REFUS : {n} occurrence(s) pour « {motif} » dans {f} (attendu 1)"); sys.exit(1)
    txt = re.sub(motif, rempl, txt, count=1, flags=re.M)
open(f, "w", encoding="utf-8").write(txt)
PY

if git diff --quiet -- "$FICHIER"; then
  echo "deja a $TAG : rien a deployer"
  attendre "$TAG" && fin "servi : $TAG" 0 || fin "NON ABOUTI : $TAG pas servi (le fichier est deja a ce tag)" 2
fi

# Le fichier dans le message : sinon staging et prod donnent deux commits identiques.
git commit -q -m "deploiement : $TAG ($FICHIER) [skip ci]" -- "$FICHIER" || fin "NON ABOUTI : commit impossible" 2
COMMIT="$(git rev-parse HEAD)"

pousse=0
for i in 1 2 3 4; do
  if git push -q origin HEAD:"$BRANCHE"; then pousse=1; break; fi
  git pull -q --rebase origin "$BRANCHE" || fin "NON ABOUTI : rebase impossible" 2
  COMMIT="$(git rev-parse HEAD)"
done
[ "$pousse" = 1 ] || fin "NON ABOUTI : push refusé après 4 essais" 2
out commit "$COMMIT"   # apres le push : un rebase de nouvelle tentative change le SHA, l ancien n existe pas dans le depot
echo "commit pousse : $(git rev-parse --short HEAD)"

if attendre "$TAG"; then fin "servi : $TAG" 0; fi
echo "::error::$TAG jamais servi dans le délai"

if [ "$RETOUR" != "true" ]; then fin "NON ABOUTI : $TAG non servi, retour arrière désactivé" 2; fi
git revert --no-edit "$COMMIT" >/dev/null 2>&1 || fin "NON ABOUTI : revert impossible, intervention humaine" 2
pousse=0
for i in 1 2 3 4; do
  if git push -q origin HEAD:"$BRANCHE"; then pousse=1; break; fi
  git pull -q --rebase origin "$BRANCHE" || fin "NON ABOUTI : revert non pousse" 2
done
# Sans ce controle : l ancienne version, jamais remplacee, faisait annoncer un retour arriere que Git n a pas recu.
[ "$pousse" = 1 ] || fin "NON ABOUTI : revert non pousse apres 4 essais, le depot porte encore $TAG" 2
if [ -n "$VP" ] && attendre "$VP"; then fin "RETOUR ARRIERE : $VP de nouveau servie" 3; fi
fin "NON ABOUTI : revert pousse, $VP pas encore servie : à vérifier" 2
