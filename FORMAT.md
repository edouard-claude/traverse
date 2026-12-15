# Territoire v1

Extension `.traverse`, UTI `com.edouardclaude.traverse.territory`. Base SQLite à pages entières, suivie de 32 octets binaires SHA-256 calculés sur les pages. Le lecteur vérifie cette empreinte, la version SQLite `user_version=1`, `quick_check`, les métadonnées, les coordonnées et les références des segments. L’empreinte détecte les corruptions accidentelles, elle n’authentifie pas l’émetteur. Importer uniquement des paquets de confiance. Limites du lecteur actuel de 300 Mo et 2 millions de segments.

Le chargement s’effectue en lecture seule. La copie temporaire et le fichier actif partagent le même répertoire dans Application Support pour un remplacement atomique. Le fichier fourni dans le bundle reste disponible.

| Table | Convention |
|---|---|
| metadata | JSON avec région, révision, origine, empreintes, dates, licence, fuseau, côté de circulation, profil, corrections et compteurs. Emprise ouest, sud, est, nord. |
| point | Identifiant OSM, longitude x et latitude y WGS84 en degrés. Bits 1 axe exclu, 2 traversée, 4 feu routier, 8 entrée publique candidate. |
| feature | Tags bruts des feux, traversées, entrées et barrières. |
| way | Identifiant OSM, classe, nom et tags bruts. Les classes _water et _wall fournissent les contours d’eau, obstacles et bâtiments. |
| segment | Un couple consécutif de points a, b d’un chemin. Les arcs fwd et rev valent 0 interdit, 1 vélo, 2 à pied. Coût multiplicatif et indicateur de traversée. L’identifiant local est commun aux deux sens et valable pour cette révision. Pour une correction persistante, viser l’identifiant OSM du chemin et son sens. |
| spatial | R-tree par segment. À l’ouverture, Swift indexe en mémoire les enveloppes par cellules de 0,001 degré. Les mêmes segments servent au rendu local. |
| relation | Membres OSM ordonnés et tags des restrictions. |
| movement | Identifiant de relation, nœud via ou 0, séquence de chemins, indicateur only. Les restrictions conditionnelles non interprétées restent appliquées en permanence. |
| place | Noms locaux des points d’intérêt et coordonnées. |

Le graphe suit exclusivement les références de nœuds OSM. Aucune intersection géométrique ajoutée. La recherche A* mémorise l’arc précédent et les suffixes utiles aux restrictions par plusieurs chemins. Les deux sens et les transitions vélo/marche sont indépendants. Les coûts sont des mètres pondérés, sans estimation de temps réel. Les horaires variables ne sont pas évalués. Les accès conditionnels non interprétés sont écartés.

Les corrections acceptent `exclude` avec `forward`, `backward` ou `both`, ou `tags` avec `both` et un dictionnaire de tags sur un chemin existant. Chaque entrée précise les identifiants, la date et la source. Les tags de correction ne créent aucune liaison entre objets disjoints.
