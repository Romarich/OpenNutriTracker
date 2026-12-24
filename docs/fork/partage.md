# Partager le stock et les recettes à deux

Deux téléphones (ou plus) partagent le même frigo grâce à un petit serveur
installé à la maison, sur un Raspberry Pi. Fonctionnalité propre à ce fork,
proche de l'issue upstream
[#79](https://github.com/simonoppowa/OpenNutriTracker/issues/79).

| Partagé | Reste sur chaque téléphone |
| ------- | -------------------------- |
| Stock, son historique et emplacements | Journal, eau, jeûne, activités |
| Liste de courses | Poids, profil, objectifs |
| Programme des repas | Aliments personnalisés, favoris |
| Recettes, avec leur photo | Réglages, emplacements repliés |

## Installer le serveur sur le Raspberry Pi

Il faut un Raspberry Pi sous Raspberry Pi OS (Pi 2 ou plus récent, sauf les
Pi Zero de première génération), allumé en permanence et branché au réseau de
la maison.

1. **Donner une adresse fixe au Pi.** Dans l'interface de la box, chercher
   « bail DHCP statique » ou « réservation d'adresse » et y associer le Pi.
   Sinon son adresse peut changer et les téléphones ne le trouvent plus.
2. **Ouvrir un terminal sur le Pi** (ou `ssh` depuis un ordinateur) et lancer :

   ```sh
   curl -L https://codeload.github.com/Romarich/OpenNutriTracker/tar.gz/refs/heads/claude/project-thread-raxe7y \
     | tar xz --strip-components=1 --wildcards '*/household_server'
   cd household_server
   sudo ./install.sh
   ```

   Une fois la branche fusionnée, remplacer la fin de l'adresse par
   `refs/heads/main`.
3. **Afficher la première invitation** :

   ```sh
   sudo foyer-invitation
   ```

   Un QR code s'affiche, avec l'adresse et le code en clair en dessous.

Le serveur redémarre tout seul avec le Pi.

## Connecter les téléphones

1. Premier téléphone, sur le wifi de la maison : **Profil**, **Frigo et
   placards**, icône de partage en haut à droite. Entrer son prénom, puis
   **Scanner l'invitation** (ou saisir l'adresse et le code).
2. Sur ce téléphone, **Inviter quelqu'un** affiche un nouveau QR code. Le
   deuxième téléphone le scanne de la même façon.

`sudo foyer-invitation` crée toujours un **nouveau** foyer : pour rejoindre
celui qui existe, l'invitation vient d'un téléphone déjà connecté.

Rien n'est effacé en rejoignant : les deux stocks sont réunis. Une recette
présente à l'identique sur les deux téléphones n'est gardée qu'une fois. Un
aliment saisi des deux côtés apparaît en double, à supprimer à la main.

## Au quotidien

- Un changement part après une à deux secondes. L'autre téléphone le reçoit en
  15 secondes environ si l'appli est ouverte, sinon à sa prochaine ouverture.
- Sans réseau, tout continue de marcher. Les changements partent dès que le
  serveur répond à nouveau.
- Si les deux téléphones ont changé la même chose entre-temps :
  - quantités du stock : les deux sont comptées (500 g, 100 g pris d'un côté
    et 200 g de l'autre, il reste 200 g) ;
  - champs différents d'un même article : les deux changements sont gardés ;
  - même champ : le dernier changement gagne ;
  - article supprimé d'un côté, modifié de l'autre : il est supprimé, sauf s'il
    a été réapprovisionné. Une recette modifiée, elle, est conservée.
- Si beaucoup d'éléments disparaissent d'un coup d'un téléphone, l'appli
  demande confirmation avant de les supprimer chez l'autre.

## Avec la sauvegarde de l'appli

Importer une sauvegarde sur un téléphone qui partage est sans risque pour les
autres :

- un aliment mangé, une course faite ou un repas retiré depuis la sauvegarde ne
  revient pas, même sur un téléphone neuf ;
- une recette modifiée depuis garde sa version actuelle ;
- une recette supprimée depuis revient, sur tous les téléphones.

Le partage lui-même n'est pas dans la sauvegarde : sur un téléphone neuf, il
faut une nouvelle invitation.

## Depuis l'extérieur de la maison, avec ZeroTier

Le serveur n'est pas exposé sur internet. Hors de la maison, les téléphones le
joignent par le réseau ZeroTier, qui chiffre tout le trajet. Chaque téléphone
qui partage doit avoir ZeroTier installé, être autorisé sur le même réseau
(console ZeroTier) et avoir la connexion active. Ensuite, deux cas :

- **ZeroTier donne accès à tout le réseau de la maison** (une route vers
  `192.168.x.x` existe dans la console) : rien à changer, l'adresse habituelle
  du Pi marche partout.
- **ZeroTier est installé sur le Pi lui-même** : utiliser l'adresse ZeroTier du
  Pi. Pour la connaître :

  ```sh
  sudo zerotier-cli listnetworks
  ```

  Elle est à la fin de la ligne, par exemple `10.147.17.5/24` : on garde
  `10.147.17.5`. Pour créer l'invitation directement avec elle :

  ```sh
  sudo foyer-invitation 10.147.17.5
  ```

  Sur un téléphone déjà connecté : **Changer l'adresse du serveur**, puis
  `10.147.17.5`. Les invitations qu'il crée ensuite portent cette adresse. Elle
  marche aussi à la maison, tant que ZeroTier est actif sur le téléphone.

Si ZeroTier est coupé, l'appli continue de fonctionner et se synchronise à son
retour.

L'appli n'accepte une adresse en `http://` que si elle est privée : `10.x.x.x`,
`172.16.x.x` à `172.31.x.x` ou `192.168.x.x`. Si le réseau ZeroTier distribue
d'autres adresses, choisir une de ces plages dans sa console. À la maison sans
ZeroTier, la liaison est lisible par quelqu'un déjà connecté au wifi.

## Entretien

- **Sauvegardes** : une par nuit, les 7 dernières gardées dans
  `/var/lib/foyer/pb_data/backups`. Elles sont sur la carte SD du Pi : en
  copier une ailleurs de temps en temps. Chaque téléphone garde aussi une
  copie complète de ce qui est partagé.
- **Mettre à jour** : refaire l'étape 2 de l'installation. Les données restent.
- **Voir ce qui se passe** : `systemctl status foyer` et
  `journalctl -u foyer -n 50`.
- **Téléphone perdu** : depuis un autre, **Retirer du foyer**.
- **Tout désinstaller** : `sudo systemctl disable --now foyer`. Les données
  restent dans `/var/lib/foyer` tant qu'on ne supprime pas ce dossier.

## Comment c'est fait

- `household_server/` : [PocketBase](https://pocketbase.io) avec une migration
  (les tables) et des routes en JavaScript (`/api/household/…`). La version est
  fixée à 0.40.6 dans `install.sh`. C'est la dernière publiée sur GitHub : le
  projet a déménagé sur <https://ganigeorgiev.com/pocketbase>. Une future mise
  à jour devra changer l'adresse de téléchargement.
- `lib/features/household_sync/` : le client. Chaque téléphone retient la
  dernière version de chaque ligne sur laquelle il s'est accordé avec le
  serveur ; la différence avec ses propres boîtes Hive est ce qu'il a à
  envoyer. Le serveur refuse une écriture basée sur une version dépassée, le
  téléphone fusionne alors à trois voies et recommence. L'horloge des
  téléphones ne sert qu'à départager deux changements du même champ.
- Android ne bloque pas l'accès en `http://` au réseau local tant que l'appli
  vise le SDK 36. À partir du SDK 37, il faudra demander la permission
  `ACCESS_LOCAL_NETWORK` : à prévoir quand upstream montera `targetSdkVersion`.
- Partager une nouvelle sorte de donnée revient à écrire un `SyncSource` et à
  l'ajouter dans `HouseholdSyncModule`. Le serveur ne change pas.
- Lignes ajoutées hors du module : l'appel dans `lib/main.dart`, celui qui
  entoure l'import de sauvegarde dans `export_import_bloc.dart`, l'icône dans
  `pantry_screen.dart`, et `crypto` dans `pubspec.yaml` (déjà présent comme
  dépendance indirecte).

Les tests tournent avec un serveur en mémoire. Pour les lancer aussi contre
le vrai serveur, donner le chemin d'un exécutable PocketBase :

```sh
HOUSEHOLD_SERVER_BIN=/chemin/vers/pocketbase flutter test test/unit_test/household_sync
```
