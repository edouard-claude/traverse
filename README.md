# Traverse

GPS vélo familial pour iPhone. [Traverse](App) calcule les trajets sur le téléphone avec un [moteur Swift](Core). [TeleportOS](teleportos) prépare les territoires OpenStreetMap sur Mac. Le dépôt inclut [Chiang Mai](Delivery/ChiangMai.traverse) et son [audit](Audit/README.md).

<img src="Audit/Search27.png" alt="Recherche" width="25%"> <img src="Audit/Turn27.png" alt="Guidage à vélo" width="25%"> <img src="Audit/Walk27.png" alt="Traversée à pied" width="25%">

## Installation

Branche et déverrouille l’iPhone. Double-clique sur [Installer.command](Installer.command). Choisis une équipe Apple que tu peux utiliser pour cette app. Xcode signe la version Release, puis le script installe et lance Traverse. Pour inspecter les appareils et les équipes sans inscription, lance `./Installer.command --check`.

Si Xcode réclame une authentification, ouvre [Traverse.xcodeproj](Traverse.xcodeproj), vérifie le compte dans Settings > Accounts et sélectionne ton équipe dans Signing & Capabilities. Choisis l’iPhone et lance avec ⌘R. Le déploiement cible iOS 17 ou plus récent. Garde la même équipe et le même identifiant lors des mises à jour. Le script suffixe l’identifiant par l’équipe.

## Premier trajet

Autorise la position précise pendant l’utilisation. Chiang Mai est déjà intégré. Pour essayer l’import, envoie [ChiangMai.traverse](Delivery/ChiangMai.traverse) par AirDrop. Ouvre le fichier avec Traverse ou enregistre-le dans Fichiers puis utilise « … » et « Importer un territoire ». Un import reçu en guidage attend la fin du trajet.

Choisis une destination avec « Où vas-tu ? » ou « Placer un point ». L’appui long pose directement une épingle. Le crayon change le départ. Vérifie le repère d’arrivée et l’accès proposé. La distance à l’épingle est à vol d’oiseau. Les derniers mètres hors tracé restent à vérifier. Si nécessaire, place l’épingle sur la rue publique devant l’établissement. Le trait rouge délimite la couverture.

Au guidon, le bleu indique les portions à vélo et les pointillés ambre les portions à pied. Les passages OSM ne sont pas vérifiés sur place. La carte ne connaît ni la couleur des feux ni les conditions actuelles. Si une rue est fermée, utilise « Options », « Éviter ce tronçon » et confirme la portion rouge. « Terminer » efface ces exclusions. La carte locale s’active hors réseau et peut aussi être forcée dans le menu. Le guidage fonctionne au premier plan.

## Données et vérification

Le projet Xcode est autonome. Les sources Swift du moteur sont partagées avec SwiftPM. Les modifications du projet se reportent dans [project.yml](project.yml) puis `xcodegen generate`.

```sh
swift test -c release
./teleportos build --config regions/chiang-mai.json --output Delivery/ChiangMai.traverse
./rebuild.command
```

La dernière commande reconstruit le paquet, la fixture et l’audit puis exécute les tests. Elle nécessite uv, osmium-tool et Python 3. Le PBF pilote est conservé dans `data/cm.osm.pbf`. Pour changer de millésime, adapte la source et la révision dans [la configuration](regions/chiang-mai.json), remplace le PBF par un extrait smart avec marge et révise [les exclusions](regions/moat.json). L’importeur s’arrête sur une référence absente. Pour une autre ville, change l’emprise, le côté de circulation, les sources, les règles documentées et les corrections. Les scripts d’audit des douves sont spécifiques à Chiang Mai.

Les tests Xcode du schéma Traverse utilisent le simulateur, une position simulée, la recherche de Tha Phae Gate et un trajet de démonstration. Autorise la localisation dans le simulateur avant ces tests. Les arguments simulateur `-demo -preview`, `-demo`, `-demo -walk` rejouent les vues de contrôle.

Voir [la recette](Audit/README.md), [le format](FORMAT.md), [les statistiques](Delivery/ChiangMai.audit.json) et [les passages](Audit/gates.json).

© les contributeurs OpenStreetMap. Données dérivées sous [ODbL 1.0](https://www.openstreetmap.org/copyright), extrait Thaïlande [Geofabrik](https://download.geofabrik.de/asia/thailand/).
