# Partie 1 — Architecture interne de Neo4j

**Master IA — Bases de données NoSQL — 2025/2026 — Dakar Institut of Technology**

---

## 1.1 Vue d'ensemble

Neo4j est un SGBD **orienté graphe natif** (native graph storage + native graph
processing). Contrairement aux bases qui simulent un graphe au-dessus de tables ou de
documents, Neo4j stocke physiquement nœuds, relations et propriétés sous une forme
optimisée pour la **traversée**.

## 1.2 Le moteur de stockage natif

Neo4j répartit les données sur plusieurs **store files** à enregistrements de taille fixe :

| Store | Contenu | Taille d'enregistrement |
|-------|---------|-------------------------|
| `neostore.nodestore.db` | nœuds | 15 octets |
| `neostore.relationshipstore.db` | relations | 34 octets |
| `neostore.propertystore.db` | propriétés | 41 octets |
| `*.labelscanstore` / index | labels & index | variable |

Chaque enregistrement étant de **taille fixe**, l'accès à l'élément `n` se fait par
simple calcul d'offset (`id × taille`) → accès direct O(1), sans recherche.

## 1.3 Index-free adjacency (le cœur de la performance)

C'est la caractéristique fondamentale : **chaque nœud pointe physiquement vers ses
relations, et chaque relation vers ses nœuds** (listes doublement chaînées). Traverser
une relation = suivre un pointeur, indépendamment de la taille totale du graphe.

- **SGBDR** : une jointure recalcule à chaque fois une correspondance de clés via un
  index → coût **O(log N)** par saut, qui explose avec la profondeur (jointures en
  cascade).
- **Neo4j** : un saut = déréférencement de pointeur → coût **O(1)** par relation
  traversée, **indépendant du volume total**. C'est ce qui rend les requêtes de
  profondeur variable (plus court chemin, cycles, recommandation) praticables.

Les index (B-tree / RANGE, TEXT, POINT, FULLTEXT) ne servent qu'à **trouver le ou les
nœuds de départ** de la traversée ; ils ne sont pas utilisés pour la traversée elle-même.

## 1.4 Couches logicielles

```
        ┌─────────────────────────────────────────────┐
        │  Applications / pilotes (Bolt, HTTP)          │
        ├─────────────────────────────────────────────┤
        │  Cypher : parseur → planificateur → runtime   │
        ├─────────────────────────────────────────────┤
        │  Core API / Traversal API / GDS / APOC        │
        ├─────────────────────────────────────────────┤
        │  Gestionnaire de transactions (ACID, WAL)     │
        ├─────────────────────────────────────────────┤
        │  Caches : page cache (stores mappés en RAM)   │
        ├─────────────────────────────────────────────┤
        │  Store files (node / relationship / property) │
        └─────────────────────────────────────────────┘
```

- **Bolt** : protocole binaire propriétaire (port 7687) utilisé par les pilotes.
- **Cypher** : langage déclaratif ; le planificateur produit un plan (visible via
  `PROFILE` / `EXPLAIN`), exécuté par un runtime (interprété ou compilé/pipelined en
  édition Enterprise).
- **Page cache** : les store files sont mappés en mémoire ; un graphe qui tient en
  page cache se traverse quasi intégralement en RAM.
- **Transaction log (WAL)** : garantit la **durabilité** (rejoué au redémarrage).

## 1.5 Architecture distribuée — le *Causal Cluster* (production)

> La maquette déploie **une seule instance** (l'examen ne demande pas d'exploiter un
> cluster). En production, Neo4j Enterprise se déploie en **Causal Cluster** :

```
                 ┌──────────── clients ────────────┐
                 │        (pilote cluster-aware)     │
                 ▼                                   ▼
        ┌─────────────── CORE servers (Raft) ───────────────┐
        │   Core 1 (leader)   Core 2 (follower)   Core 3 ... │  ← consensus, écritures
        └───────────────────────────────────────────────────┘
                 │ réplication asynchrone
                 ▼
        ┌──────────── READ REPLICAS (scale lecture) ─────────┐
        │        RR-1        RR-2        RR-3   ...           │  ← lectures massives
        └───────────────────────────────────────────────────┘
```

- **Core servers** : forment un groupe de consensus **Raft**. Les écritures sont
  validées lorsqu'une **majorité (quorum)** de cores les a journalisées → tolérance à
  `(N-1)/2` pannes (3 cores tolèrent 1 panne). C'est l'équivalent conceptuel du
  *write concern majority* de MongoDB.
- **Read replicas** : copies en lecture seule alimentées par transaction-log shipping ;
  elles absorbent la charge analytique sans peser sur les cores.
- **Causal consistency** : le client reçoit un **bookmark** après une écriture et le
  présente à sa lecture suivante ; le serveur garantit alors de voir *au moins* cette
  écriture (« read-your-own-writes »), même sur une read replica en léger retard.

## 1.6 Positionnement CAP

En cas de partition réseau, un Causal Cluster privilégie la **cohérence** : si le
leader Raft perd le quorum, il cesse d'accepter les écritures jusqu'à une nouvelle
élection → comportement **CP** (comme MongoDB). La disponibilité en lecture reste
assurée par les read replicas (données éventuellement légèrement en retard).

## 1.7 Choix de déploiement de la maquette

| Choix | Justification |
|-------|---------------|
| Instance unique (pas de cluster) | L'examen évalue l'architecture *décrite*, pas l'exploitation ; le clustering est Enterprise-only et fragile à outiller en TP. |
| Neo4j 5 Enterprise (licence éval) | Débloque multi-base et clustering pour la description ; APOC + GDS disponibles. |
| APOC | Génération de données par lots (`apoc.periodic.iterate`). |
| Graph Data Science (GDS) | Algorithmes du use case : Dijkstra, PageRank, Louvain. |
| Page cache 512 Mo, heap 1 Go | Dimensionné pour un laptop ; le jeu de test tient en cache. |

**Environnement effectivement déployé** (relevé sur la maquette) :

```
CALL dbms.components()  ->  "Neo4j Kernel"  version "5.26.28"  edition "enterprise"
RETURN apoc.version()   ->  "5.26.28"
RETURN gds.version()    ->  "2.13.11"
```

> **À compléter (facultatif) :** capture d'écran du Neo4j Browser (`:sysinfo`) pour
> illustrer visuellement la mémoire (heap / page cache) et l'état de la base.
