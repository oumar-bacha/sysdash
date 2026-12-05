# sysdash : Tableau de bord système en Bash

Projet semestriel du module **Systèmes d'Exploitation** (UIR / ESIN), Pr. Ilias Tougui.

`sysdash` est un tableau de bord en ligne de commande, écrit en **Bash**. Il tourne en boucle
avec un menu et interroge le **système réel** (pas de données simulées) pour :

- surveiller le système en direct (CPU, charge, mémoire, processus) en lisant `/proc` ;
- analyser des journaux : top des IP, erreurs 404, échecs d'authentification ;
- auditer la sécurité : comptes, permissions, fichiers modifiables, SUID/SGID, `umask`.

## Équipe

| Nom | Pseudo GitHub | Parties réalisées |
|---|---|---|
| Oumar Bacha | `oumar-bacha` |  Jalons 1 et 2 (menu, moniteur), README, creation du dépot |
| Loukkani Houda | `houda-uir` | Jalons 4 et 5 (audit, robustesse), rapport | 
| Malak Barka | `barkamalak61-lang` | Jalon 3 (analyse de logs), vidéo de démonstration |

## Prérequis

- Un environnement **Linux** (Ubuntu recommandé). Le script lit `/proc`, qui n'existe pas sous
  Windows ni sous macOS.
  - Sous Windows : **WSL** (`wsl --install` dans PowerShell en administrateur, puis ouvrir Ubuntu).
  - Sous macOS : une machine virtuelle Ubuntu, ou **GitHub Codespaces** (Linux dans le navigateur).
- **Bash** et `git` (installés par défaut ou via `sudo apt install git`).

Aucune dépendance externe : uniquement Bash et les outils standard de Linux
(`awk`, `sed`, `grep`, `sort`, `uniq`, `find`, `cut`, `stat`...).

## Installation

```bash
git clone https://github.com/oumar-bacha/sysdash.git
cd sysdash
chmod +x code/sysdash.sh
```

## Utilisation

Afficher l'aide :
```bash
./code/sysdash.sh --help
```

Lancer le tableau de bord (depuis n'importe quel dossier) :
```bash
./code/sysdash.sh
```

Le menu s'affiche en boucle :
```
1) Moniteur  2) Logs  3) Audit  4) Quitter
Choix :
```
Tapez le numéro de l'option puis `Entrée`. Un choix invalide affiche une erreur et le menu revient.

### Option 1 : Moniteur système

Affiche, avec un rafraîchissement automatique (toutes les 20 secondes environ, ou aussitôt après une saisie validée) :

- le **pourcentage de CPU**, calculé en lisant `/proc/stat` deux fois à 1 seconde d'écart ;
- la **charge moyenne** (1, 5 et 15 minutes) lue dans `/proc/loadavg` ;
- la **RAM** et le **swap** utilisés, lus dans `/proc/meminfo` ;
- les **10 premiers processus** (PID, nom, état, mémoire résidente) lus dans `/proc/[PID]/status`.

Touches (à valider avec `Entrée`) : `m` tri par mémoire, `p` tri par PID, `n` tri par nom, `q` retour au menu.

### Option 2 : Analyse de logs

Le script demande deux fichiers (appuyer sur `Entrée` pour la valeur par défaut) :

- **Log web** (format Apache/Nginx), par défaut `code/exemples/access.log` : total de lignes,
  top 10 des IP, nombre d'IP uniques, codes HTTP les plus fréquents, nombre d'erreurs **404** et
  pages concernées.
- **Log d'authentification** : nombre d'échecs `Failed password` et IP les plus fréquentes.
  Par défaut, le script utilise `/var/log/auth.log` s'il est lisible, sinon
  `code/exemples/auth_test.log`.

Les fichiers d'exemple du dossier `code/exemples/` permettent de tester sans serveur web ni
service SSH, et donnent le même résultat sur toutes les machines.

Exemple de résultat sur `access.log` :
```
Total de lignes : 6
Top 10 des IP :
      3  192.168.1.10
      2  10.0.0.5
      1  172.16.0.9
Nombre d'IP uniques : 3
Erreurs 404 : 3
```

### Option 3 : Audit des permissions

- liste des comptes locaux (nom, UID, GID, shell) lus dans `/etc/passwd` ;
- recherche d'un **second compte UID 0** autre que `root` ;
- permissions de `/etc/passwd` et `/etc/shadow` ;
- fichiers et répertoires **modifiables par tous** (bit d'écriture « autres », `-perm -0002`),
  ces derniers sans **sticky bit** ;
- fichiers **SUID** (`-perm -4000`) et **SGID** (`-perm -2000`) ;
- `umask` actuel.

La recherche porte sur les dossiers sensibles (`/etc`, `/usr/bin`, `/usr/sbin` et le dossier du
script), pour rester rapide et éviter les faux positifs sous WSL (le disque Windows `/mnt/c`
apparaît avec des droits ouverts).

Pour voir l'audit détecter une faiblesse, créez volontairement un fichier mal protégé :
```bash
touch code/exemples/test_faible.txt
chmod 666 code/exemples/test_faible.txt      # rw-rw-rw- : modifiable par tous
./code/sysdash.sh                            # option 3
rm code/exemples/test_faible.txt             # nettoyage
```

## Robustesse et codes de retour

- `trap` sur `SIGINT` (Ctrl+C) et `SIGTERM` : message « Arrêt de sysdash. » et sortie propre.
- Le menu se termine proprement si l'entrée est fermée (fin de fichier).
- Les fichiers de logs sont vérifiés (existence, lisibilité) avant analyse ; les erreurs sont écrites
  sur la sortie d'erreur (`>&2`) et la fonction renvoie `1`.

| Situation | Code de retour |
|---|---|
| Fonctionnement normal, `--help` | `0` |
| Option inconnue (ex. `--foo`) | `1` |
| Interruption par Ctrl+C (`SIGINT`) | `130` (128 + 2) |
| Arrêt par `SIGTERM` | `143` (128 + 15) |

## Limites connues

- L'audit ne parcourt que les dossiers listés ci-dessus : un fichier dangereux dans `/tmp`,
  `/home` ou `/opt` ne serait pas détecté.
- Le code de retour de `audit` n'est pas encore fiable : `find` renvoie `1` quand un dossier est
  illisible, pas quand il trouve un fichier dangereux.
- L'analyse des logs suppose le format Apache/Nginx (IP en champ 1, URL en champ 7, code en champ 9).
- Le moniteur se rafraîchit toutes les 20 secondes (délai fixe) et ses touches doivent être validées avec Entrée.
- Certains fichiers ne sont lisibles qu'avec `sudo` (par exemple `/var/log/auth.log`).

## Concepts du cours mis en œuvre

| Concept | Où dans le projet |
|---|---|
| `/proc`, états des processus (`R`, `S`, `D`, `Z`, `T`) | moniteur |
| Load average, RAM vs swap | moniteur |
| Pipes et redirections comme IPC, descripteurs 0/1/2 | logs, audit (`\|`, `>&2`, `2>/dev/null`) |
| Regex (BRE vs ERE) | `grep -E`, `sed -E`, `awk` |
| UID/GID, notation octale, `umask`, SUID/SGID | audit |
| Signaux, codes de retour | `trap`, `exit`, `return` |

## Structure du dépôt

```
sysdash/
├── code/
│   ├── sysdash.sh          # script principal (commenté)
│   └── exemples/
│       ├── access.log      # log web d'exemple
│       └── auth_test.log   # log d'authentification d'exemple
├── README.md
├── report.pdf              # rapport
└── demo.mp4                # vidéo de démonstration
```

## Avancement par jalons

| # | Jalon | État |
|---|---|---|
| 1 | Squelette : menu en boucle, sélection, `--help` | Terminé |
| 2 | Moniteur système (`/proc`), rafraîchissement, tri | Terminé |
| 3 | Analyse de logs (`grep` / `sed` / `awk`) | Terminé |
| 4 | Audit des permissions | Terminé |
| 5 | Robustesse : erreurs, codes de retour, `trap` | Terminé |

## Démonstration vidéo

* [Partie 1](https://github.com/oumar-bacha/sysdash/releases/download/demo/Demo.partie.1.mp4)
* [Partie 2](https://github.com/oumar-bacha/sysdash/releases/download/demo/demo.partie.2.mp4)
