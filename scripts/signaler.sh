#!/usr/bin/env bash
# Signale une panne par une issue du dépôt, pour que l'alerte arrive à un humain.
#
# Pourquoi : les exécutions de la chaîne sont lancées par github-actions[bot] ; le courriel d'échec natif de GitHub
# part vers celui qui a déclenché l'exécution, et rien ne prouve qu'un humain le reçoive. Une issue, elle, notifie
# toute personne qui surveille le dépôt (« Watch »), quel que soit l'auteur de l'exécution.
#
# Usage : signaler.sh panne|essai|retabli "texte"
#   panne   : ouvre une issue « panne » s'il n'y en a pas d'ouverte ; sinon ne fait rien (pas de bruit toutes les 5 min).
#   essai   : ouvre toujours une issue « essai » (témoin négatif : prouve que l'alerte part). À fermer à la main.
#   retabli : si une issue « panne » est ouverte, y écrit le rétablissement et la ferme.
# Aucun secret : seul le jeton GITHUB_TOKEN de l'exécution (permission issues: write) est utilisé.
# Un échec de signalement ne masque jamais le résultat du contrôle : il ne fait qu'émettre un avertissement.
set -u

mode="${1:?mode attendu : panne, essai ou retabli}"
texte="${2:-}"
depot="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY absent}"
lien="${GITHUB_SERVER_URL:-https://github.com}/${depot}/actions/runs/${GITHUB_RUN_ID:-?}"
quand="$(date -u '+%d/%m/%Y %H:%M UTC')"

etiquette() { gh label create "$1" --repo "$depot" --color "$2" --description "$3" >/dev/null 2>&1 || true; }
ouverte() { gh issue list --repo "$depot" --state open --label "$1" --limit 1 --json number --jq '.[0].number // empty' 2>/dev/null; }
avertir() { echo "::warning::signalement impossible ($1) : voir l'exécution $lien"; }

case "$mode" in
  panne)
    etiquette panne B60205 "Panne détectée par le contrôle de disponibilité"
    if [ -n "$(ouverte panne)" ]; then echo "Issue de panne déjà ouverte : rien de plus à signaler."; exit 0; fi
    gh issue create --repo "$depot" --label panne \
      --title "Panne : contrôle de disponibilité en échec ($quand)" \
      --body "Le contrôle de disponibilité a échoué le $quand.

$texte

Détail de l'exécution : $lien

Cette issue se ferme d'elle-même au premier contrôle de nouveau vert." || avertir "création de l'issue de panne"
    ;;
  essai)
    etiquette essai 0E8A16 "Essai du témoin négatif : prouve que l'alerte part"
    gh issue create --repo "$depot" --label essai \
      --title "Essai : témoin négatif du contrôle de disponibilité ($quand)" \
      --body "Essai lancé à la main pour prouver que l'alerte arrive. Aucune panne réelle.

$texte

Exécution : $lien

À fermer à la main une fois la notification reçue." || avertir "création de l'issue d'essai"
    ;;
  retabli)
    num="$(ouverte panne)"
    [ -z "$num" ] && exit 0
    gh issue close "$num" --repo "$depot" --comment "Rétabli : contrôle de nouveau vert le $quand. Exécution : $lien" \
      || avertir "fermeture de l'issue de panne n° $num"
    ;;
  *) echo "mode inconnu : $mode" >&2; exit 2 ;;
esac
