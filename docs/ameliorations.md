# Pistes d’amélioration du dépôt

Audit réalisé le 22 décembre 2026 sur l’état du dépôt `main` (commit `b72572e`).

Vérifications effectuées lors de l’audit :

- `bash -n scripts/ssh_setup.sh scripts/disk_setup.sh tests/ssh_setup_test.sh` : OK ;
- `bash tests/ssh_setup_test.sh` : 20 cas réseau et génération de configuration OK ;
- `python3 tests/disk_setup_test.py` : 6 tests OK ;
- `bash scripts/disk_setup.sh --plan` : échec attendu (code 1) car les UUID ne sont pas renseignés.

Ces contrôles sont isolés et ne constituent pas une validation sur une installation Omarchy réelle.

## Priorités élevées

### 1. Documentation et arborescence incohérentes

- [ ] `README.md:15`, `README.md:40` et `AGENTS.md:11` référencent `dotfiles/` et `dotfiles/README.md`, qui n’existent plus depuis la réorganisation vers `.config/` et `configurations-partielles/`.
- [ ] Documenter `configurations-partielles/` : rôle, contenu, fichiers concernés et méthode de restauration ou de fusion.
- [ ] Corriger `.gitignore:41-87` : toutes les exclusions ciblent `/dotfiles/...` et ne protègent plus `.config/...`. Lors d’une future synchronisation, des données sensibles pourraient être ajoutées au dépôt (`gh/hosts.yml`, profils navigateurs, configurations Superwhisper, réglages Code, etc.). Corriger les chemins ou revenir à une arborescence `dotfiles/`.

### 2. Aucun mécanisme de restauration ou d’application des dotfiles

- [ ] Ajouter un script ou une procédure documentée pour appliquer `.config/` sur une machine : aperçu, sauvegarde préalable, confirmation explicite et retour arrière.
- [ ] Documenter l’installation des hooks Omarchy (`omarchy hook install ...`) et la restauration des plugins.
- [ ] Clarifier la provenance et l’emplacement des configurations partielles par rapport aux dotfiles complets.

### 3. Chemins et identifiants personnels codés en dur

- [ ] `configurations-partielles/superwhisper/hypr-block.lua:5` contient `/home/gabriel/.config/superwhisper/shortcuts.lua` : utiliser `$HOME`, un chemin relatif ou documenter la substitution.
- [ ] `configurations-partielles/superwhisper/hypr-block.lua` n’est référencé dans aucune configuration Hyprland du dépôt : documenter son intégration ou le supprimer s’il est obsolète.
- [ ] `scripts/disk_setup.sh:6-11` impose de saisir les quatre UUID dans un fichier versionné. Préférer un fichier de configuration local ignoré par Git ou des arguments, pour éviter de modifier un fichier suivi.
- [ ] `scripts/disk_setup.sh:63` exécute `validate_settings` avant le mode aperçu : `bash scripts/disk_setup.sh --plan` échoue avec le code 1 tant que les UUID sont vides. Permettre un aperçu sans configuration complète ou préciser clairement le comportement.
- [ ] `configurations-partielles/…/hypr-block.lua` et `.config/hypr/bindings.lua:31-32` utilisent des valeurs spécifiques à la machine (`DP-1`, `HDMI-A-2`) ; vérifier qu’elles restent acceptables pour une restauration sur une autre installation ou prévoir un repli documenté.

### 4. Sécurité SSH perfectible

- [ ] `scripts/ssh_setup.sh:71` active `PasswordAuthentication yes`. Pour un serveur domestique, privilégier une authentification par clé (`no`) ou proposer un choix explicite, avec la procédure d’installation de `authorized_keys`.
- [ ] `--plan` est décrit comme affichant « les effets prévus » (`scripts/ssh_setup.sh:12`) mais ne fait qu’afficher l’aide (`scripts/ssh_setup.sh:88`). Aligner le texte ou afficher un aperçu réel (état du service, adresses détectées) sans modifier la machine.

## Priorités moyennes

### 5. Plugin tiers massivement versionné

- [ ] `io.github.twiking.omacontrol` représente 128 des 248 fichiers suivis (~2 Mo). La licence MIT est bien conservée, mais documenter la provenance, la version ou le commit amont et la procédure de mise à jour ; envisager un sous-module ou une installation via le gestionnaire de plugins.
- [ ] `.config/omarchy/omacontrol.json:1` contient de l’état d’exécution (`newsRead`, `newsSeeded`) mélangé aux réglages versionnés : à exclure ou à documenter.
- [ ] Le hook `.config/omarchy/hooks/theme-set.d/10-owe-sync` dépend de `socat` sans le vérifier ni le documenter.

### 6. Absence de CI et couverture limitée

- [ ] Aucun workflow GitHub Actions (`.github/` ne contient que `copilot-instructions.md`). Ajouter une CI qui lance `bash -n`, les deux tests et éventuellement `shellcheck`.
- [ ] Ajouter des contrôles de syntaxe des configurations versionnées (JSON/JSONC/TOML) et une vérification anti-secrets et anti-chemins personnels.
- [ ] Les tests SSH ne couvrent que la validation réseau et la génération de configuration ; ceux des disques ne testent que le générateur fstab extrait du script. Étendre la couverture si nécessaire.
- [ ] Les scripts et tests sont en mode `100644` : ajouter le bit exécutable si des appels directs sont souhaités.

### 7. Hygiène Git et documentation secondaire

- [ ] Le commit `b72572e` a un message `update` vide de sens, contraire aux consignes de `.github/copilot-instructions.md`. Appliquer ces consignes pour les prochains commits.
- [ ] `.config/nvim/README.md` est encore le README générique LazyVim : y documenter les personnalisations locales.
- [ ] Présenter `configurations-partielles/Code/User/settings.json` et les autres réglages partiels dans un tableau avec leur destination exacte.
