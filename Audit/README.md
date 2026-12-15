# Recette du 15 décembre 2026

## Douves

Données OSM Geofabrik du 14 décembre. Emprise de 98,93 à 99,04 E et de 18,74 à 18,84 N. Marge de 0,01 degré. Les [statistiques par classe](../Delivery/ChiangMai.audit.json) sont en kilomètres de géométrie, chaque tronçon compté une fois. Une clé absente vaut zéro kilomètre renseigné.

219 chemins de ceinture et raccords exclus dans les deux sens. [Carte de contrôle GeoJSON](ceinture.geojson) à ouvrir dans un SIG. Les chaussées et les passages ont des géométries distinctes. Les 25 [fiches](gates.json) décrivent des chaînes candidates qui peuvent partager des tronçons. Le classement intérieur/extérieur repose sur la position approximative par rapport aux douves. Le diagnostic recherche une liaison piétonne de 800 m maximum entre points incidents à un arc vélo. Les étapes suivent les identifiants OSM. Les chaussées sont indiquées par nom, identifiant et nœud partagé. Le contrôle inverse porte sur les arcs piétons. Seul le moteur Swift teste le parcours orienté complet.

171 feux routiers, 950 nœuds de traversée, 437 avec indication de marquage, 235 avec feu piéton, 399 sur un chemin de traversée utilisable. Ces ensembles se recouvrent. Quatre restrictions sans via conservées comme interdictions entre chemins. Aucune observation terrain.

## Automatisation

Sur Mac, huit tests Swift en Release. Les cas de [Routes.swift](../Tests/Routes.swift) couvrent la vieille ville, Nimman, Suan Dok, le sud des douves et le blocage physique bidirectionnel. À Suan Dok, le trajet de 98,9855 E et 18,78973 N vers 98,9773556 E et 18,7887983 N mesure 1 393 m à l’aller et 971 m au retour, dont 219 m à pied. Trajet intérieur de 679 m et extérieur de 1 197 m.

La fixture passe par osmium et TeleportOS. Elle vérifie le sens inversé, deux chaussées parallèles, les restrictions via nœud et via plusieurs chemins, l’exception vélo, le blocage d’une des deux traversées, le changement de côté de circulation et l’import corrompu. Les traces synthétiques testent le maintien à pied lors d’une dérive à l’arrêt, la reprise, l’écart confirmé et l’arrivée.

Sur simulateur iPhone 16 iOS 18.6, deux tests XCUITest. Recherche de Tha Phae Gate depuis un GPS simulé, aperçu, guidage, exclusion puis fin. Le second teste le bouton de sonnette, la sortie de guidage, le mode épingle et la recherche. Import de la fixture depuis Documents via la fonction d’ouverture de fichier, [refus après corruption](Reject.png), puis retour à Chiang Mai. Captures du vrai fond MapKit en [recherche](Search.png), [aperçu](Preview.png), [virage](Turn.png), [traversée](Walk.png) et avec [rues locales activées](Offline.png). Les cartes Apple en cache pouvaient rester visibles.

## Adresses

[20 recherches MapKit sur Mac](Search.tsv), dix lieux en thaï et en alphabet latin. Le premier résultat anglais de Chiang Mai Gate désignait un autre lieu. La requête ประตูเชียงใหม่ a donné la porte. Le contrôle Swift part de 98,9855 E et 18,78973 N et évalue les accès proposés, y compris les rues sélectionnables manuellement.

| Destination | Distance du point au terminus | Trajet | À pied |
|---|---:|---:|---:|
| Tha Phae Gate | 1 m | 1 202 m | 30 m |
| Wat Phra Singh | 68 m | 429 m | 0 m |
| Wat Chedi Luang | 72 m | 565 m | 0 m |
| MAYA | 93 m | 3 829 m | 701 m |
| Three Kings Monument | 43 m | 193 m | 0 m |
| Wat Chiang Man | 55 m | 871 m | 0 m |
| One Nimman | 17 m | 3 644 m | 315 m |
| Chiang Mai Gate | Entre deux chaussées exclues | Refus | |
| Warorot Market | Aucun trajet conforme trouvé | Refus | |
| Chiang Mai Zoo | Aucun accès retenu | Refus | |

Les distances hors graphe restent non guidées. Les refus concernent ces points précis. Essayer une autre rue publique avec l’épingle. Le test ne justifie pas à lui seul d’ajouter Google.

## À vérifier sur l’iPhone

Signature, AirDrop réel, autorisations, recherche locale, volume, alignement des chaussées, lisibilité au soleil, guidage en mode avion et comportement aux intersections. Tester trois parcours successifs, un arrêt à mi-traversée et un détour. Relever la latence des recalculs et comparer deux sessions débranchées de 30 minutes en 2D et 3D, avec modèle, batterie, chauffe, luminosité et réseau. Aucune mesure sur téléphone physique.

Contrôle complémentaire sur simulateur iPhone 18 Pro iOS 27.2 avec [recherche](Search27.png), [virage](Turn27.png) et [traversée](Walk27.png). Compilation iPhone Release arm64 sans signature. Comparaison binaire réussie entre le paquet embarqué et celui de Delivery. L’importeur refuse aussi une emprise dépassant le PBF et l’absence du côté de circulation.
