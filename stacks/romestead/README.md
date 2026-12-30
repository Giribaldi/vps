# Stack Romestead (Serveur dédié)

Serveur dédié **Romestead** basé sur l'image [`indifferentbroccoli/romestead-server-docker:v1.0.1`](https://github.com/indifferentbroccoli/romestead-server-docker) (exécutant le serveur dédié .NET 8 via DepotDownloader).

## Prérequis et ressources

| Ressource | Minimum | Recommandé |
|---|---|---|
| CPU | 2 vCPU | 4+ vCPU |
| RAM | 4 Go | 8 Go |
| Disque | 10 Go | 20 Go |
| Réseau | Port **8050/UDP** ouvert | — |

Le serveur utilise le volume local `./server-files:/home/steam/server-files` pour stocker les fichiers téléchargés par DepotDownloader, la configuration `config.json` et les sauvegardes du monde.

> [!CAUTION]
> **Piège critique — `AUTO_START_WORLD_NAME` obligatoire**
>
> Ne laissez **jamais** `AUTO_START_WORLD_NAME` vide dans `.env`. Sans nom de monde, le binaire .NET du serveur tente d'afficher un menu interactif (`Console.ReadKey`) qui échoue immédiatement en mode headless (`System.InvalidOperationException`) et fait boucler le conteneur en crash.

## Mise en route

Depuis la racine du dépôt (`/home/debian/vps-hub`) :

1. Créer le fichier `.env` local (exclu de Git) :
   ```bash
   cp stacks/romestead/.env.example stacks/romestead/.env
   chmod 600 stacks/romestead/.env
   ```
2. Éditer `stacks/romestead/.env` et renseigner au minimum :
   - `AUTO_START_WORLD_NAME` (déjà prérempli avec `RomesteadWorld`)
   - `PASSWORD` (mot de passe robuste pour limiter l'accès au serveur)
3. Valider la configuration :
   ```bash
   ./scripts/vpsctl.sh check romestead
   ```
4. Démarrer le serveur (le premier démarrage télécharge les fichiers du serveur via DepotDownloader) :
   ```bash
   ./scripts/vpsctl.sh start romestead
   ```
5. Suivre les logs :
   ```bash
   ./scripts/vpsctl.sh logs romestead 100
   ```

Ouvrir / autoriser le port **UDP 8050** (ou la valeur de `PORT`) dans le pare-feu de l'hébergeur. Traefik n'intervient pas pour le trafic de jeu UDP.

## Commandes console en direct

Le conteneur lit les commandes runtime depuis `/tmp/romestead-stdin`. Utilisez le helper sécurisé du CLI :

```bash
./scripts/vpsctl.sh cmd romestead "list"
./scripts/vpsctl.sh cmd romestead "save"
./scripts/vpsctl.sh cmd romestead "say Redémarrage dans 5 minutes"
./scripts/vpsctl.sh cmd romestead "kick <joueur>"
./scripts/vpsctl.sh cmd romestead "ban <joueur>"
./scripts/vpsctl.sh cmd romestead "unban <joueur>"
```

Commandes principales disponibles : `save`, `quicksave`, `stop`, `quickstop`, `list`, `say <message>`, `kick <player>`, `ban <player>`, `unban <player>`.

## Sauvegarde, arrêt et mise à jour

- **Sauvegarde** (envoie `save` si le serveur tourne, puis archive `server-files/`) :
  ```bash
  ./scripts/vpsctl.sh backup romestead
  ```
- **Arrêt propre** (le conteneur exécute `stop` automatiquement pour sauvegarder avant extinction, délai de grâce 30s) :
  ```bash
  ./scripts/vpsctl.sh stop romestead
  ```
- **Mise à jour** (toujours sauvegarder avant !) :
  ```bash
  ./scripts/vpsctl.sh backup romestead
  ./scripts/vpsctl.sh update romestead
  ```
  Note : si `UPDATE_ON_START=true`, le serveur vérifie aussi les mises à jour du jeu à chaque démarrage.

## Notes de migration / sauvegarde

Les dossiers `stacks/romestead/server-files/`, `stacks/romestead/backups/` et `stacks/romestead/.env` sont strictement exclus de Git. Copiez régulièrement les archives de sauvegarde hors du VPS.
