# Examen NoSQL — Neo4j (base orientée graphe)
### Master IA · Bases de données NoSQL · Domaine applicatif : **Mobilité / Livraison (UrbanMove Graph)**

Instance Neo4j 5 (APOC + Graph Data Science) déployée avec Docker, couvrant les
**4 parties** de l'examen : architecture, modèle de données, cohérence, use case.

> L'examen porte sur une base **hors MongoDB**. Ce dossier est le pendant Neo4j du
> devoir MongoDB (`../../devoir/`) et en reprend la structure (Docker + scripts + Makefile + rapport).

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

> **Soutenance :** ouvrir `docs/presentation.html` dans un navigateur — flèches ← → pour
> naviguer, `F` plein écran, `P` pour exporter en PDF.

## 7. Correspondance parties de l'examen → livrables

| Partie | Sujet | Où |
|--------|-------|----|
| 1 | Architecture interne | `docs/ARCHITECTURE.md`, `docker-compose.yml` |
| 2 | Modèle de données (natif vs relationnel + modélisation) | `docs/RAPPORT.md` §2, `cypher/schema/` |
| 3 | Modèle de cohérence & transactions | `docs/RAPPORT.md` §3, `cypher/consistency/`, `make consistency` |
| 4 | Use case + requêtes critiques natives | `docs/RAPPORT.md` §4, `cypher/usecase/`, `make usecase` |

> Livrables attendus : **rapport rédigé** (`docs/RAPPORT.md`) · **config + code** (ce dossier) · **support de soutenance 15 min** (à produire, voir plan de travail).
