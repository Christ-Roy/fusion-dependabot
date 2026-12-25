#!/usr/bin/env bash
# Essai de reveiller.sh contre un petit serveur local : une app qui se fait attendre, une cassée, une « endormie », des adresses fausses.
set -uo pipefail; cd "$(dirname "$0")"; P=$((20000 + RANDOM % 20000))
python3 - "$P" <<'PY' &
import http.server,sys,time
class H(http.server.BaseHTTPRequestHandler):
    n={}
    def log_message(s,*a): pass
    def do_GET(s):
        k=s.path; s.n[k]=s.n.get(k,0)+1; c,b=200,b"ok"
        if k=="/lente": time.sleep(4)
        if k=="/tarde" and s.n[k]<2: c,b=503,b"attente"
        if k=="/cassee": c,b=500,b"erreur"
        if k=="/dort": b=b"endormie"
        if k=="/vide": c,b=204,b""
        s.send_response(c); s.send_header("content-length",str(len(b))); s.end_headers(); s.wfile.write(b)
http.server.ThreadingHTTPServer(("127.0.0.1",int(sys.argv[1])),H).serve_forever()
PY
srv=$!; trap 'kill $srv' EXIT; sleep 1; U="http://127.0.0.1:$P"; r=0
cas() { nom="$1" voulu="$2" delai="$3"; shift 3; s="$(DELAI=$delai bash reveiller.sh "$@" 2>&1)"; c=$?; if [ $c = "$voulu" ]; then echo "ok   $nom"; else echo "RATE $nom : code $c au lieu de $voulu : $s"; r=1; fi; }
cas "app lente et app en retard, ensemble" 0 20 "$U/lente" "$U/tarde"
cas "code attendu écrit" 0 5 "$U/vide|204"
cas "code attendu différent" 1 4 "$U/bonne|204"
cas "app cassée" 1 4 "$U/cassee" "$U/bonne"
cas "« endormie » n'est pas une réponse" 1 4 "$U/dort"
cas "serveur injoignable" 1 4 "http://127.0.0.1:1/"
cas "aucune adresse" 2 4
cas "adresse illisible" 2 4 "app.exemple/sante"
exit $r
