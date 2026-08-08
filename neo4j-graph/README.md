# Examen NoSQL — Neo4j (base orientée graphe)
### Master IA · Bases de données NoSQL · Domaine applicatif : **Mobilité / Livraison (UrbanMove Graph)**

Instance Neo4j 5 (APOC + Graph Data Science) déployée avec Docker, couvrant les
**4 parties**  : architecture, modèle de données, cohérence, use case.


---

## 1. Prérequis
- Docker + Docker Compose v2
- ~2 Go de RAM libre
- Ports libres : **7474** (Neo4j Browser) et **7687** (Bolt)

## 2. Déploiement en une commande
```bash
cd examen/neo4j-graph
cp .env.example .env    # puis renseigner NEO4J_PWD (>= 8 caractères)
make setup      # démarre Neo4j + attend la disponibilité + applique le schéma
make data       # génère le jeu de données (par défaut 20 000 trips)
```
Puis ouvrir le **Neo4j Browser** : http://localhost:7474 — user `neo4j`, mot de passe dans `.env`.

## 3. Exécuter les démonstrations (une par requête critique)
```bash
make usecase       # enchaîne les 4 démos ci-dessous
make demo1         # Partie 4 — plus court chemin (Cypher shortestPath + GDS Dijkstra)
make demo2         # Partie 4 — recommandation (filtrage collaboratif de graphe)
make demo3         # Partie 4 — détection de fraude (cycles, device sharing)
make demo4         # Partie 4 — communautés & centralité (GDS Louvain / PageRank)
make consistency   # Partie 3 — transactions ACID & rollback atomique
make status        # compteurs de nœuds / relations
```

### 3.1 Les 4 démos expliquées

> Chaque script `cypher/usecase/*.cypher` porte en tête la version détaillée
> (question métier · ce qu'on met en exergue · lecture pas à pas · avantage Neo4j).


| | Démo 1 — Plus court chemin |
|---|---|
| **Question métier** | Quel itinéraire de la Zone-0 à la Zone-8 ? (ETA + routage du champion) |
| **Ce qu'on montre** | Le chemin est une **primitive du langage**, en deux variantes : le moins de **sauts** (`shortestPath` natif) et le moins de **minutes** (GDS Dijkstra pondéré par `time_min`). Les deux itinéraires peuvent différer — c'est tout l'intérêt. |
| **Comment ça marche** | Ancrage des 2 zones par index, puis parcours en largeur **bidirectionnel** (on avance depuis la source *et* la cible). Pour la version pondérée, GDS charge une **projection en mémoire** du seul sous-graphe des routes et y exécute Dijkstra en parallèle. |
| **Avantage Neo4j** | En SQL : `WITH RECURSIVE`, illisible, sans optimalité pondérée, qui rejoue une jointure sur toute la table à chaque niveau. Ici l'*index-free adjacency* fait qu'une relation se suit par pointeur → **3 db hits** mesurés (`PROFILE`). Le coût suit le **voisinage parcouru**, pas la taille de la base. |

| | Démo 2 — Recommandation de champions |
|---|---|
| **Question métier** | Quels champions proposer au rider #1, qu'il n'a jamais pris, mais que des riders semblables plébiscitent ? |
| **Ce qu'on montre** | Le raisonnement métier et le motif de graphe sont **la même phrase** : *moi → mes courses → mes champions ← leurs courses ← riders comme moi*. Filtrage collaboratif sans ML, sans profil déclaré. |
| **Comment ça marche** | **Étape 1** : la chaîne de 4 sauts remonte les *pairs* ; `count(DISTINCT d)` = nombre de champions partagés = score de similarité → top 25. **Étape 2** : les champions de ces pairs, moins ceux déjà pris, éliminés par l'anti-motif `NOT EXISTS { … }`. `count(*)` pondère par la fréquence d'usage. |
| **Avantage Neo4j** | En SQL : 4–5 auto-jointures sur 20 000 courses + un `NOT IN` corrélé, coût lié au **volume de la table**. Ici la traversée est **locale** : ~57 700 db hits, fonction de l'activité du rider, pas de la base → compatible **temps réel** là où le SQL finirait en batch nocturne. |

| | Démo 3 — Détection de fraude au parrainage |
|---|---|
| **Question métier** | Qui abuse du programme de parrainage (faux comptes, auto-parrainage en boucle) ? |
| **Ce qu'on montre** | La fraude n'est pas dans les lignes, elle est dans la **forme du réseau** : aucun compte n'est anormal isolément, c'est leur agencement qui trahit. |
| **Comment ça marche** | **(a) Anneaux** : `(u)-[:REFERRED*2..8]->(u)` — la même variable des deux côtés de la flèche = détection de cycle en une ligne. **(b) Appareil partagé** : regroupement sur `device_id` (ce point-là, SQL le fait aussi bien — sa valeur est d'être croisable avec (a) dans la même requête). **(c) Super-parrains** : degré sortant > 20, lu localement sur le nœud. |
| **Avantage Neo4j** | Un cycle en SQL exige une CTE récursive **avec garde anti-boucle** matérialisant tous les chemins → batch, voire export vers un outil tiers. Ici : requête **en ligne**. Et ajouter un nouveau motif de fraude = écrire un nouveau dessin, **sans toucher au schéma**. |

| | Démo 4 — Communautés & centralité |
|---|---|
| **Question métier** | Sur qui appuyer une campagne de parrainage, et quels groupes se forment naturellement ? (marketing *et* risque) |
| **Ce qu'on montre** | Le passage de la **requête** (« je cherche un motif ») à l'**analytique de graphe** (« je calcule une propriété globale du réseau »), livrée avec le SGBD. |
| **Comment ça marche** | Projection en mémoire du graphe de parrainage, déclarée **UNDIRECTED** (parrainer / être parrainé = même lien social, Louvain a besoin de cette symétrie). **PageRank** : influence pondérée — être parrainé par un ambassadeur vaut plus qu'être parrainé par un compte isolé. **Louvain** : communautés par maximisation de la **modularité**, leur nombre est découvert, pas imposé. |
| **Avantage Neo4j** | En SQL, rien de tout cela n'existe : il faudrait exporter vers Python/Spark, calculer ailleurs, réimporter — une chaîne ETL avec des données déjà périmées. Ici : même base, même session, ~50 algorithmes GDS. La projection en mémoire isole l'analytique lourde du graphe transactionnel. |

**Recoupement entre les requêtes 3 et 4 :** le compte **#100**, détecté comme
super-parrain par la requête 3, ressort aussi **premier au PageRank** en requête 4
(~13× le second). Deux approches indépendantes sur le même graphe désignent le même
compte suspect — la fraude structurelle produit une signature d'influence artificielle.

## 4. Arrêt / réinitialisation
```bash
make down          # arrête le conteneur (données conservées)
make destroy       # supprime conteneur + volumes (RAZ totale)
```

---

## 5. Modèle de graphe (domaine UrbanMove)

**Nœuds :** `User` (rider) · `Driver` (champion) · `Trip` (course) · `Zone` (quartier) · `Payment` · `Wallet`

**Relations :**
```
(:User)-[:REQUESTED]->(:Trip)-[:SERVED_BY]->(:Driver)
(:Trip)-[:FROM]->(:Zone)      (:Trip)-[:TO]->(:Zone)
(:Zone)-[:ROAD_TO {distance_km, time_min}]->(:Zone)
(:User)-[:PAID]->(:Payment)-[:FOR]->(:Trip)
(:User)-[:REFERRED]->(:User)
```

## 6. Arborescence
```
neo4j-graph/
├── docker-compose.yml        # instance Neo4j (APOC + GDS)
├── .env                      # version, identifiants, volumétrie
├── Makefile                  # raccourcis (make setup / data / demo1..4 ...)
├── cypher/
│   ├── schema/               # contraintes & index (Partie 2)
│   ├── data/                 # générateur de jeu de données (Partie 4)
│   ├── usecase/              # les 4 requêtes critiques (Partie 4)
│   ├── consistency/          # transactions ACID (Partie 3)
│   └── status.cypher         # compteurs (make status)
└── docs/
    ├── ARCHITECTURE.md       # Partie 1 — architecture interne + Causal Cluster
    ├── RAPPORT.md            # rapport rédigé (les 4 parties)
    └── presentation.html     # support de soutenance 15 min (ouvrir dans un navigateur)
```



## 7. Correspondance parties de l'examen → livrables

| Partie | Sujet | Où |
|--------|-------|----|
| 1 | Architecture interne | `docs/ARCHITECTURE.md`, `docker-compose.yml` |
| 2 | Modèle de données (natif vs relationnel + modélisation) | `docs/RAPPORT.md` §2, `cypher/schema/` |
| 3 | Modèle de cohérence & transactions | `docs/RAPPORT.md` §3, `cypher/consistency/`, `make consistency` |
| 4 | Use case + requêtes critiques natives | `docs/RAPPORT.md` §4, `cypher/usecase/`, `make usecase` |

