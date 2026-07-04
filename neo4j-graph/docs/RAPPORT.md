# Rapport — Neo4j : base de données orientée graphe
**Master IA — Bases de données NoSQL — 2025/2026**
**Dakar Institut of Technology**

- **Groupe 1 :** DIARRA Kodana Adama · CHAKVOURNE Frederic · DJIDOHOKRIN Samuel · BANIGANTE Kpapou
- **Base retenue :** **Neo4j** (orientée graphe, langage Cypher)
- **Domaine applicatif :** plateforme de mobilité & livraison **UrbanMove Graph**
- **Code source :** `examen/neo4j-graph/` (voir `README.md`)

---

## Introduction — Choix de la base et du domaine

UrbanMove est une plateforme de mobilité (VTC, moto-taxi, livraison) dont les données
sont **fondamentalement relationnelles au sens des connexions** : qui commande quoi, qui
transporte qui, quelles zones sont reliées par quelles routes, qui a parrainé qui. Ces
questions sont des **traversées de graphe** — le paradigme où Neo4j excelle et où le
modèle relationnel s'effondre en jointures récursives coûteuses.

Le use case retenu (§4) mobilise quatre traitements qu'il est **difficile ou impossible**
d'exprimer élégamment en SQL : plus court chemin, recommandation par filtrage
collaboratif, détection de fraude par motifs, détection de communautés. C'est la
justification du choix technologique demandée par l'énoncé.

---

## Partie 1 — Architecture

> Traitée en détail dans **`docs/ARCHITECTURE.md`**. Synthèse ci-dessous.

- **Stockage natif** : store files à enregistrements de taille fixe (accès O(1) par offset).
- **Index-free adjacency** : chaque nœud pointe vers ses relations → un saut = un
  déréférencement de pointeur, **O(1) indépendant du volume**, contre O(log N) par
  jointure en SQL.
- **Couches** : Bolt → Cypher (parseur/planificateur/runtime) → API cœur/GDS/APOC →
  gestionnaire de transactions (ACID, WAL) → page cache → stores.
- **Distribué** : *Causal Cluster* (cores en consensus Raft + read replicas), causal
  consistency par **bookmarks**, positionnement **CP**.

**Environnement déployé** (`CALL dbms.components()`, `apoc.version()`, `gds.version()`) :

```
name           | version   | edition
"Neo4j Kernel" | "5.26.28" | "enterprise"
APOC           : 5.26.28
Graph Data Science (GDS) : 2.13.11
```

---

## Partie 2 — Modèle de données

### 2.1 Le modèle natif : *property graph*

Neo4j implémente le **labeled property graph** :

- **Nœuds** portant un ou plusieurs **labels** (`:User`, `:Trip`, …).
- **Relations** **typées et orientées** (`[:REQUESTED]`, `[:ROAD_TO]`), toujours entre
  deux nœuds, pouvant porter des **propriétés** (ex. `time_min` sur `ROAD_TO`).
- **Propriétés** clé-valeur sur nœuds *et* relations.
- Modèle **schema-optional** : pas de schéma imposé, mais contraintes et index possibles.

### 2.2 Comparaison au modèle relationnel

| Aspect | Relationnel (SQL) | Neo4j (graphe) |
|--------|-------------------|----------------|
| Entité | ligne de table | nœud + label |
| Attribut | colonne | propriété |
| Lien | clé étrangère + jointure | **relation** stockée physiquement |
| Lien N-N | table d'association | relation directe (+ propriétés) |
| Parcours de lien | JOIN recalculé, O(log N)/saut | pointeur suivi, O(1)/saut |
| Chemin de profondeur variable | CTE récursive lourde | motif natif `-[:X*..k]->` |
| Schéma | rigide, imposé a priori | souple, optionnel |
| Intégrité | contraintes FK/CHECK | contraintes d'unicité/existence |

**Idée clé :** ce qui est une *jointure coûteuse* en SQL devient une *relation de
première classe* en graphe — d'où l'écart de performance qui se creuse avec la profondeur.

### 2.3 Modélisation du use case UrbanMove

```
(:User {id,name,country,signup_at})
  -[:REQUESTED]-> (:Trip {id,trip_type,status,price,requested_at,country})
                    -[:SERVED_BY]-> (:Driver {id,name,vehicle,rating,country})
                    -[:FROM]->      (:Zone {id,name,country,lat,lon})
                    -[:TO]->        (:Zone)
(:Zone) -[:ROAD_TO {distance_km,time_min}]-> (:Zone)
(:User) -[:PAID]->  (:Payment {id,amount,method,created_at}) -[:FOR]-> (:Trip)
(:User) -[:REFERRED]-> (:User)
```

**Choix de modélisation :**
- Le lieu de départ/arrivée est modélisé en **nœud `Zone` relié** (et non en propriété)
  car les zones sont partagées, reliées entre elles (réseau routier) et interrogées pour
  elles-mêmes (plus court chemin) — un attribut plat interdirait la traversée.
- `ROAD_TO` porte `distance_km`/`time_min` : les **propriétés de relation** permettent
  la pondération des algorithmes de chemin.
- Le parrainage est une relation `User→User` : les motifs de fraude (cycles, densité)
  deviennent des requêtes de graphe.

**Contraintes & index** (`cypher/schema/01-constraints-indexes.cypher`) : unicité des
`id` par label (clé primaire + index de soutien) et index secondaires sur les propriétés
filtrées (`country`, `status`, `trip_type`, `requested_at`).

---

## Partie 3 — Modèle de cohérence & transactions

### 3.1 Transactions ACID (mono-instance)

Neo4j est **pleinement ACID**, contrairement à beaucoup de bases NoSQL :

| Propriété | Mise en œuvre |
|-----------|---------------|
| **Atomicité** | tout ou rien ; échec ⇒ rollback intégral |
| **Cohérence** | contraintes (unicité, existence) validées à la transaction |
| **Isolation** | **read-committed** par défaut ; verrous en écriture sur nœuds/relations touchés |
| **Durabilité** | write-ahead **transaction log**, rejoué au redémarrage |

Isolation par défaut = *read-committed* : une transaction ne lit jamais de données non
validées, mais des lectures répétées peuvent différer (pas de *repeatable read*). Des
**verrous explicites** peuvent être posés pour renforcer l'isolation si nécessaire.

**Démonstration** (`make consistency`, `cypher/consistency/`) : transfert atomique entre
portefeuilles, puis transaction volontairement invalide dont le rollback laisse le solde
**inchangé** → preuve d'atomicité. Sortie réelle :

```
1) Transfert atomique A -> B (200) validé :
   portefeuille | solde
   "W-A"        | 800
   "W-B"        | 700

2) Rollback manuel d'un débit de 100 sur A :
   "W-A"        | 800        (le débit annulé ne laisse aucune trace)

3) Atomicité SUR ERREUR — débit de 100 puis violation de contrainte :
   > An error occurred while in an open transaction. The transaction will be
   > rolled back and terminated. Error: Node already exists with ... id = 'W-A'
   Vérification : "W-A" | 800   ← le débit N'A PAS été appliqué : la transaction
                                   en échec a été ENTIÈREMENT annulée.
```

### 3.2 Cohérence en cluster (Causal Cluster)

| Mécanisme | Garantie |
|-----------|----------|
| Consensus **Raft** sur les cores | écriture validée après **quorum** (majorité) |
| **Causal consistency** (bookmarks) | « read-your-own-writes » même sur read replica |
| Read replicas | cohérence **à terme** (léger retard de réplication) |
| Routage cluster-aware | écritures → leader, lectures → replicas |

### 3.3 Positionnement CAP
Système **CP** : en cas de perte de quorum, les écritures sont suspendues jusqu'à
réélection ; la cohérence prime sur la disponibilité en écriture.

---

## Partie 4 — Use case : « UrbanMove Graph »

### 4.1 Justification du choix technologique
Les quatre traitements ci-dessous sont soit **impossibles**, soit **très inefficaces** en
relationnel (jointures récursives), et **natifs** en Cypher/GDS — d'où le recours à Neo4j.

### 4.2 Jeu de données
`make data` génère (paramétrable dans `.env`) : `NB_ZONES` zones + réseau routier
connexe par pays, `NB_USERS` riders, `NB_DRIVERS` champions, `NB_TRIPS` courses (+
paiements), un graphe de parrainage incluant des **motifs de fraude injectés**.

Volumétrie réelle générée (`make status`) :

```
nœuds                        relations
"Trip"    | 20000            "REQUESTED" | 20000
"Payment" | 16987            "SERVED_BY" | 20000
"User"    |  2000            "FROM"      | 20000
"Driver"  |   400            "TO"        | 20000
"Zone"    |    40            "PAID"      | 16987
                             "FOR"       | 16987
                             "REFERRED"  |   691
                             "ROAD_TO"   |   104
```
Soit **≈ 39 400 nœuds** et **≈ 114 000 relations**.

### 4.3 Requêtes critiques (langage natif Cypher)

| # | Requête | Fichier | Mécanisme |
|---|---------|---------|-----------|
| 1 | Plus court chemin entre deux zones | `usecase/01-shortest-path.cypher` | `shortestPath` + GDS Dijkstra pondéré |
| 2 | Recommandation de champions | `usecase/02-recommendation.cypher` | filtrage collaboratif de graphe |
| 3 | Détection de fraude au parrainage | `usecase/03-fraud-detection.cypher` | cycles, device sharing, densité |
| 4 | Communautés & centralité | `usecase/04-community-centrality.cypher` | GDS Louvain + PageRank |

#### Requête 1 — Plus court chemin (`make demo1`)
```
// Dijkstra pondéré par le temps (GDS), sur le graphe de routes projeté
MATCH (s:Zone {id:0}), (t:Zone {id:8})
CALL gds.shortestPath.dijkstra.stream('roads',
  {sourceNode:id(s), targetNode:id(t), relationshipWeightProperty:'time_min'})
YIELD totalCost, nodeIds
RETURN totalCost, [n IN nodeIds | gds.util.asNode(n).name];

Résultat : temps_total_min = 27.0   itinéraire = ["Zone-0", "Zone-8"]
```

#### Requête 2 — Recommandation (`make demo2`)
```
champion_recommande | vehicule | note | score_recommandation
237                 | "car"    | 4.5  | 5
347                 | "moto"   | 5.0  | 4
160                 | "car"    | 3.4  | 4
362                 | "van"    | 4.8  | 3
...                 | ...      | ...  | ...  (top 10)
```

#### Requête 3 — Détection de fraude (`make demo3`)
```
Anneaux de parrainage (cycles) :
  point_entree=0  taille_anneau=8  comptes=[0,1,2,3,4,5,6,7,0]   (+ 7 rotations)

Comptes liés par un même appareil :
  "DEV-FRAUD-2" | 61 comptes | [100,200,201,202,...]
  "DEV-FRAUD-1" |  8 comptes | [0,1,2,3,4,5,6,7]

Super-parrains (densité anormale) :
  super_parrain=100  appareil="DEV-FRAUD-2"  filleuls=60
```

#### Requête 4 — Communautés & centralité (`make demo4`)
```
PageRank (influence)          Louvain (communautés)
user | pagerank               communaute | taille
100  | 25.283   <-- #1        845        | 93
1157 |  1.941                 1507       | 23
204  |  1.858                 1157       | 11
```
> **Fil rouge :** le super-parrain **#100** détecté en fraude (Req. 3) est aussi le nœud
> le plus central au **PageRank** (Req. 4) — deux algorithmes indépendants sur le même
> graphe convergent vers le même compte suspect.

#### Efficacité : `PROFILE` (preuve de l'index-free adjacency)

| Requête | Db hits | Lignes | Commentaire |
|---------|--------:|-------:|-------------|
| Plus court chemin (`shortestPath`) | **3** | 1 | 2 nœuds trouvés par index + 1 relation suivie par pointeur → coût quasi nul, **indépendant de la taille du graphe** |
| Recommandation (double traversée + `NOT EXISTS`) | ~57 700 | 10 | reste modéré malgré 20 000 trips : seul le voisinage du rider est parcouru |

Le contraste illustre la thèse de la Partie 1 : une traversée localisée ne « paie » que
les relations qu'elle suit, là où l'équivalent SQL rejouerait des jointures sur
l'ensemble des tables.

### 4.4 Argumentaire de complexité
La complexité vient de la **combinaison** : un même graphe sert le routage géographique
(pondéré), la recommandation temps réel, la détection de fraude topologique et
l'analyse de réseau social — chacun exploitant une facette différente du modèle graphe.

---

## Conclusion

Neo4j répond au besoin d'UrbanMove là où le relationnel échoue : les **connexions** sont
des citoyens de première classe, traversées en O(1) grâce à l'*index-free adjacency*, et
les requêtes critiques (chemins, recommandation, fraude, communautés) s'expriment
nativement. Le modèle reste **ACID** (rare en NoSQL), avec une montée en charge par
*Causal Cluster* (Raft + read replicas, causal consistency).

**Limites de la maquette :** instance unique (le clustering est décrit mais non déployé),
volumétrie de laptop. En production : Causal Cluster 3 cores + read replicas, TLS, RBAC
Enterprise, sauvegardes.

**Répartition du travail :**

| Membre | Contribution principale |
|--------|-------------------------|
| DIARRA Kodana Adama | Infrastructure Docker, génération du jeu de données, démo live |
| CHAKVOURNE Frederic | Partie 1 (architecture) & Partie 3 (cohérence / transactions) |
| DJIDOHOKRIN Samuel | Partie 2 (modèle de données, comparaison au relationnel) |
| BANIGANTE Kpapou | Partie 4 (use case & requêtes Cypher critiques) |

_(À ajuster selon la répartition réelle du groupe.)_

---

## Annexes
- `docs/ARCHITECTURE.md` — architecture interne détaillée (Partie 1).
- Scripts Cypher : `cypher/schema/`, `cypher/data/`, `cypher/usecase/`, `cypher/consistency/`.
- Sorties des commandes `make` (status, usecase, consistency).
- Diagramme du modèle de graphe (à exporter depuis le Neo4j Browser).
