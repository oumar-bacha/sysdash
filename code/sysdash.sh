#!/usr/bin/env bash
# Dossier où se trouve ce script (permet de trouver code/exemples où qu'on le lance)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Jalon 5 - Sortie propre en cas de signal
arreter() {
  printf '\nArrêt de sysdash.\n' >&2
  exit "$1"
}

trap 'arreter 130' SIGINT
trap 'arreter 143' SIGTERM
usage() {
  echo "Usage: $0 [--help]"
  echo "Tableau de bord système : moniteur, logs, audit."
}

# Affiche RAM et swap en Mo (valeurs lues dans /proc/meminfo, en Ko)
mem_info() {
  local total avail swt swf
  total=$(awk '/^MemTotal/ {print $2}' /proc/meminfo)
  avail=$(awk '/^MemAvailable/ {print $2}' /proc/meminfo)
  swt=$(awk '/^SwapTotal/ {print $2}' /proc/meminfo)
  swf=$(awk '/^SwapFree/ {print $2}' /proc/meminfo)
  echo "RAM     : $(( (total - avail) / 1024 )) / $(( total / 1024 )) Mo utilisés"
  echo "Swap    : $(( (swt - swf) / 1024 )) / $(( swt / 1024 )) Mo utilisés"
}

# Pourcentage de CPU utilisé, mesuré sur 1 seconde
cpu_usage() {
  local cpu user nice system idle iowait irq softirq steal _
  read -r cpu user nice system idle iowait irq softirq steal _ < /proc/stat
  local idle1=$((idle + iowait))
  local total1=$((user + nice + system + idle + iowait + irq + softirq + steal))
  sleep 1
  read -r cpu user nice system idle iowait irq softirq steal _ < /proc/stat
  local idle2=$((idle + iowait))
  local total2=$((user + nice + system + idle + iowait + irq + softirq + steal))
  local dtotal=$((total2 - total1))
  local didle=$((idle2 - idle1))
  if [[ $dtotal -eq 0 ]]; then
  echo 0
  return
  fi
  echo $(( 100 * (dtotal - didle) / dtotal ))
}

# Affiche les 10 premiers processus. Argument : mem, pid ou nom (critère de tri)
list_processes() {
  local key dir pid
  case $1 in
    pid) key="-k1,1n" ;;
    nom) key="-k2,2" ;;
    *)   key="-k4,4nr" ;;
  esac
  printf "%-7s %-18s %-5s %10s\n" PID NOM ETAT "MEM(Ko)"
  for dir in /proc/[0-9]*; do
    pid=${dir#/proc/}
    [[ -r $dir/status ]] || continue
    awk -v pid="$pid" '
      /^Name:/  {n=$2}
      /^State:/ {s=$2}
      /^VmRSS:/ {m=$2}
      END {print pid, n, s, m+0}' "$dir/status" 2>/dev/null
  done | sort $key | head -10 | awk '{printf "%-7s %-18s %-5s %10s\n", $1, $2, $3, $4}'
}

# Moniteur système : se rafraîchit toutes les ~2 s, touches pour trier ou quitter
monitor() {
  local tri=mem touche l1 l5 l15 statut
  while true; do
    clear
    echo "=== Moniteur système ($(date +%T)) ==="
    echo "CPU     : $(cpu_usage) %"
    read -r l1 l5 l15 _ < /proc/loadavg
    echo "Charge  : $l1 (1 min)  $l5 (5 min)  $l15 (15 min)"
    mem_info
    echo
    list_processes "$tri"
    echo
    echo "[m] tri mémoire  [p] tri PID  [n] tri nom  [q] retour au menu"
    # Jalon 5 - Revenir au menu si l'entrée est fermée
    read -rsn1 -t 1 touche
    statut=$?
    
    if [[ $statut -eq 1 ]]; then
      return 0
    fi
    
    case $touche in
      q) break ;;
      m) tri=mem ;;  
      p) tri=pid ;;
      n) tri=nom ;;
    esac
  done
}

# Analyse un log web (format Apache/Nginx) : IP, codes HTTP, erreurs 404
analyse_logs() {
  local log_file="${1:-$SCRIPT_DIR/exemples/access.log}"
  local total unique_ip n404

  if [[ ! -f $log_file ]]; then
    echo "Fichier de log introuvable : $log_file" >&2
    return 1
  fi
  # Jalon 5 - Vérifier la lecture avant de lancer l'analyse
  if [[ ! -r $log_file ]]; then
    echo "Fichier de log illisible : $log_file" >&2
    return 1
  fi
  echo "=== Analyse du log : $log_file ==="
  echo

  total=$(wc -l < "$log_file")
  echo "Total de lignes : $total"
  echo

  echo "Top 10 des IP :"
  sed -E 's/^([0-9.]+) .*/\1/' "$log_file" | sort | uniq -c | sort -rn | head -10 \
    | awk '{printf "   %4d  %s\n", $1, $2}'
  echo

  unique_ip=$(awk '{print $1}' "$log_file" | sort -u | wc -l)
  echo "Nombre d'IP uniques : $unique_ip"
  echo

  echo "Codes HTTP les plus fréquents :"
  awk '{print $9}' "$log_file" | grep -E '^[0-9]{3}$' | sort | uniq -c | sort -rn | head -5 \
    | awk '{printf "   %4d  %s\n", $1, $2}'
  echo

  n404=$(awk '$9 == 404' "$log_file" | wc -l)
  echo "Erreurs 404 : $n404"
  awk '$9 == 404 {print $7}' "$log_file" | sort | uniq -c | sort -rn | head -5 \
    | awk '{printf "   %4d  %s\n", $1, $2}'
}

# Compte les échecs de connexion SSH et affiche les IP les plus fréquentes
auth_failures() {
  local f="$1"
if [[ -z $f ]]; then
  # vrai log système s'il est lisible, sinon le fichier d'exemple
  if [[ -r /var/log/auth.log ]]; then
    f=/var/log/auth.log
  else
    f="$SCRIPT_DIR/exemples/auth_test.log"
  fi
fi
  if [[ ! -r $f ]]; then
    echo "Fichier illisible ou absent : $f (essayez avec sudo)" >&2
    return 1
  fi
  echo "Échecs d'authentification : $(grep -c 'Failed password' "$f")"
  grep 'Failed password' "$f" | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' \
    | sort | uniq -c | sort -rn | head -5
}


# Jalon 4 - Audit des comptes et des permissions
audit() {
  local resultat=0
  local out

  if [[ ! -r /etc/passwd ]]; then
    echo "Impossible de lire /etc/passwd" >&2
    return 1
  fi

  echo "=== Comptes locaux (nom:UID:GID:shell) ==="
  cut -d: -f1,3,4,7 /etc/passwd

  echo
  echo "=== Comptes UID 0 autres que root ==="
  out=$(awk -F: '$3 == 0 && $1 != "root" {print $1}' /etc/passwd)
  if [[ -n $out ]]; then
    echo "$out"
    resultat=1
  else
    echo "Aucun"
  fi

  echo
  echo "=== Permissions de /etc/passwd et /etc/shadow ==="
  ls -l /etc/passwd /etc/shadow 2>/dev/null

   echo
  echo "Analyse en cours (recherche sur tout le disque, patientez)..."
  echo "=== Fichiers modifiables par les autres ==="
  find / \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /mnt \) -prune \
    -o -type f -perm -0002 -print 2>/dev/null || resultat=1

  echo
  echo "=== Répertoires modifiables par les autres, sans sticky bit ==="
  find / \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /mnt \) -prune \
    -o -type d -perm -0002 ! -perm -1000 -print 2>/dev/null || resultat=1

  echo
  echo "=== Fichiers SUID ==="
  find / \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /mnt \) -prune \
    -o -type f -perm -4000 -print 2>/dev/null || resultat=1

  echo
  echo "=== Fichiers SGID ==="
  find / \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /mnt \) -prune \
    -o -type f -perm -2000 -print 2>/dev/null || resultat=1

  echo
  echo "Umask actuel : $(umask)"
  return "$resultat"
}

menu() {
  while true; do
    echo
    echo "1) Moniteur  2) Logs  3) Audit  4) Quitter"
    # Jalon 5 - Quitter le menu si l'entrée est fermée
    read -rp "Choix : " c || return 0
    case $c in
      1) monitor ;;
      2) read -rp "Fichier log web [exemples/access.log] : " f || return 0
      analyse_logs "$f" 
      echo
      read -rp "Fichier auth [auth.log ou exemple] : " a || return 0
      auth_failures "$a" ;; 
      3) audit ;;
      4) echo "Au revoir"; break ;;
      *) echo "Choix invalide" >&2 ;;
    esac
  done
}

case $1 in
  --help|-h) usage; exit 0 ;;
  "")        menu ;;
  *)         echo "Option inconnue : $1" >&2; usage; exit 1 ;;
esac
