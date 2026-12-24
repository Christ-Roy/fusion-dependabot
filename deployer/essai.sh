#!/usr/bin/env bash
# essai.sh [chemin de deployer.sh] : depot jetable, faux serveur (fichier://), aucun reseau. Sortie 0 si tout est vert.
set -uo pipefail
S="$(realpath "${1:-$(dirname "$0")/deployer.sh}")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; ko=0
v() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ko=1; fi; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null   # depots jetables locaux : un core.hooksPath du poste remplacerait le refus simule
mkdir -p "$T/bin"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/sleep"; chmod +x "$T/bin/sleep"   # pas d attente reelle
neuf() {   # depot distant + clone de travail ; $T/servi = ce que rend l app
  rm -rf "$T/d" "$T/c" "$T/a" "$T/out"; git init -q --bare -b main "$T/d"; git clone -q "$T/d" "$T/c" 2>/dev/null
  ( cd "$T/c"; mkdir -p k; echo "tag: v1" > k/prod.yaml; git add k; git -c user.name=e -c user.email=e@e commit -qm base; git push -q origin HEAD:main ); echo '{"version":"v1"}' > "$T/servi"; : > "$T/out"
}
lancer() { ( cd "$T/c"; env PATH="$T/bin:$PATH" TAG=v2 FICHIER=k/prod.yaml SUBSTITUTIONS='^(tag: ).*=>\g<1>{TAG}' URL_SANTE="file://$T/servi" CLE_VERSION=version DELAI=1 BRANCHE=main RETOUR=true GITHUB_OUTPUT="$T/out" bash "$S" 2>&1 ); }
sortie() { grep '^commit=' "$T/out" | tail -1 | cut -d= -f2; }
tete() { git -C "$T/d" show main:k/prod.yaml; }

neuf; echo '{"version":"v2"}' > "$T/servi"; lancer >/dev/null; r=$?
v "cas normal : code 0, tag pousse" '[ $r = 0 ] && [ "$(tete)" = "tag: v2" ]'
v "le message nomme le fichier" 'git -C "$T/d" log -1 --format=%s main | grep -qF "k/prod.yaml"'

neuf; echo '{"version":"v2"}' > "$T/servi"   # un autre commit arrive avant nous : push refuse, puis rebase
git clone -q "$T/d" "$T/a"; ( cd "$T/a"; echo x > autre; git add autre; git -c user.name=e -c user.email=e@e commit -qm autre; git push -q origin HEAD:main )
lancer >/dev/null; r=$?
v "apres rebase : la sortie commit existe dans le depot distant" '[ $r = 0 ] && [ "$(sortie)" = "$(git -C "$T/d" rev-parse main)" ]'

neuf; lancer >/dev/null; r=$?
v "version jamais servie : retour arriere pousse, code 3" '[ $r = 3 ] && [ "$(tete)" = "tag: v1" ]'

neuf   # le depot refuse le SECOND push (le revert) : ne jamais annoncer un retour arriere
printf '#!/bin/sh\nn=$(cat %s 2>/dev/null || echo 0); echo $((n+1)) > %s; [ "$n" -lt 1 ]\n' "$T/n" "$T/n" > "$T/d/hooks/pre-receive"; chmod +x "$T/d/hooks/pre-receive"; rm -f "$T/n"
o=$(lancer); r=$?
v "revert refuse par le depot : code 2, jamais « retour arriere »" '[ $r = 2 ] && ! grep -q "RETOUR ARRIERE" <<<"$o"'
exit $ko
