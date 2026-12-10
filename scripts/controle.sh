#!/usr/bin/env bash
# Contrôle de disponibilité : pages publiques, certificats, DNS et messagerie des domaines.
# Aucun secret, aucune adresse interne (décision du 18/11/2026, Central_Dogma 06-decisions/2026-11-18).
# Usage : controle.sh "hote1 hote2" "domaine1 domaine2" ["nom=https://…/sante …"]
# Le 3e argument (facultatif) : pages de santé des bases (couche 2, 18/11/2026).
# Elles rendent 200 {"etat":"ok"} ou 503 {"etat":"ko"} ; tout autre code est une panne.
set -uo pipefail
HOTES="$1"; DOMAINES="$2"; SANTE="${3:-}"
SEUIL_LENT=8        # secondes : au-delà, la page est jugée trop lente
SEUIL_CERT=14       # jours : un certificat qui expire plus tôt est en alerte
echec=0
ligne() { printf '| %s | %s | %s |\n' "$1" "$2" "$3"; }
echo "| Contrôle | Résultat | Détail |"; echo "|---|---|---|"
# Une page lente ou un certificat illisible ne passe en KO qu'après un second essai,
# 20 s plus tard : une seule mesure lente venait d'un runner chargé (dette D13 de la
# DSI, 10/12/2026 : id. le 07/12 à 18 h 10, grana. le 08/12 à 23 h 48, certificat de
# grana. « illisible » le 01/12, chaque fois vert au passage suivant).
mesure_page() { curl -sS -o /dev/null -w '%{http_code} %{time_total}' --max-time 20 --retry 2 --retry-delay 5 "https://$1/" 2>&1 || echo "000 0"; }
page_ok() { local code=${1%% *} t=${1##* }; [[ "$code" =~ ^(2|3) ]] && awk -v t="$t" -v s="$SEUIL_LENT" 'BEGIN{exit !(t<s)}'; }
lire_cert() { echo | timeout 15 openssl s_client -servername "$1" -connect "$1:443" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2; }
for h in $HOTES; do
  r=$(mesure_page "$h"); note=""
  if ! page_ok "$r"; then sleep 20; r2=$(mesure_page "$h"); note=" (1er essai : HTTP ${r%% *} en ${r##* }s)"; r=$r2; fi
  code=${r%% *}; t=${r##* }
  if page_ok "$r"; then ligne "$h" "ok" "HTTP $code en ${t}s$note"
  else ligne "$h" "**KO**" "HTTP $code en ${t}s$note"; echec=1; fi
  fin=$(lire_cert "$h"); [ -z "$fin" ] && { sleep 20; fin=$(lire_cert "$h"); }
  if [ -n "$fin" ]; then
    jours=$(( ( $(date -d "$fin" +%s) - $(date +%s) ) / 86400 ))
    if [ "$jours" -ge "$SEUIL_CERT" ]; then ligne "$h (certificat)" "ok" "expire dans $jours j"
    else ligne "$h (certificat)" "**KO**" "expire dans $jours j"; echec=1; fi
  else ligne "$h (certificat)" "**KO**" "illisible (deux essais)"; echec=1; fi
done
# DNS sur HTTPS, deux résolveurs (dns.google puis Cloudflare), deux tours à 20 s
# d'écart. Avant le 10/12/2026, une seule requête à dns.google : un échec de la
# requête se lisait « MX absent » (dette D13 : 05/12, 07/12, 09/12, jamais confirmé
# au passage suivant). Une requête qui échoue n'est plus un enregistrement absent :
# seuls tous les résolveurs, aux deux tours, peuvent conclure à une absence.
doh() {
  local nom=$1 type=$2 tour url r
  for tour in 1 2; do
    for url in "https://dns.google/resolve?name=$nom&type=$type" "https://cloudflare-dns.com/dns-query?name=$nom&type=$type"; do
      r=$(curl -fsS --max-time 15 -H 'accept: application/dns-json' "$url" 2>/dev/null) || continue
      # Status 0 = NOERROR ; une réponse sans enregistrement du type demandé ne suffit pas à
      # conclure tant qu'un autre résolveur n'a pas été interrogé.
      if echo "$r" | grep -q '"Status": *0' && echo "$r" | grep -q '"Answer"'; then echo "$r"; return 0; fi
    done
    [ "$tour" = 1 ] && sleep 20
  done
  return 1
}
for d in $DOMAINES; do
  mx=$(doh "$d" MX | grep -o '"data": *"[^"]*"' | head -1 | sed -E 's/.*"data": *"([^"]*)"/\1/')
  spf=$(doh "$d" TXT | grep -c 'v=spf1'); dmarc=$(doh "_dmarc.$d" TXT | grep -c 'v=DMARC1')
  if [ -n "$mx" ] && [ "$spf" -ge 1 ] && [ "$dmarc" -ge 1 ]; then ligne "$d (messagerie)" "ok" "MX, SPF et DMARC présents"
  else ligne "$d (messagerie)" "**KO**" "MX=${mx:-absent} SPF=$spf DMARC=$dmarc (deux résolveurs, deux tours)"; echec=1; fi
done
for u in $SANTE; do
  nom=${u%%=*}; u=${u#*=}
  # Pas de --retry de curl ici : il rejoue aussi un 503, et le rejeu vers -o /dev/null sort en
  # erreur 23 (constaté le 18/11/2026). On ne rejoue que l'absence de réponse.
  for essai in 1 2 3; do
    code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 "$u" 2>/dev/null) || code=000
    [ "$code" != "000" ] && break; sleep 5
  done
  if [ "$code" = "200" ]; then ligne "base $nom (santé)" "ok" "tâches planifiées et appels sortants sans erreur sur 30 min"
  elif [ "$code" = "503" ]; then ligne "base $nom (santé)" "**KO**" "la base signale une anomalie : voir les journaux de la fonction sante"; echec=1
  else ligne "base $nom (santé)" "**KO**" "page de santé injoignable (HTTP $code)"; echec=1; fi
done
exit $echec
