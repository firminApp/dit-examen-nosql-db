// ============================================================================
//  Partie 4 — Requête critique #4 : COMMUNAUTÉS & CENTRALITÉ (GDS)
// ============================================================================
//
//  QUESTION MÉTIER
//    « Qui sont les riders influents sur qui appuyer une campagne de
//      parrainage, et quels groupes d'utilisateurs se forment naturellement ? »
//    Usage marketing (ambassadeurs, ciblage par communauté) ET usage risque
//    (une communauté trop dense autour d'un seul compte = signal de fraude).
//
//  CE QU'ON MET EN EXERGUE
//    On passe des requêtes (« je cherche un motif ») à l'ANALYTIQUE DE GRAPHE
//    (« je calcule une propriété globale du réseau »). Ces algorithmes n'ont
//    aucun équivalent en SQL : ils sont ITÉRATIFS et raisonnent sur la
//    structure entière, pas sur des lignes. Ils sont ici livrés avec le SGBD.
//
//  LECTURE DE LA REQUÊTE
//    0.  PROJECTION — `gds.graph.project('social', 'User', {REFERRED: ...})`
//        charge en mémoire une vue compacte du seul graphe de parrainage.
//        Elle est déclarée UNDIRECTED : « avoir parrainé » et « avoir été
//        parrainé » relèvent du même lien social, et Louvain a besoin de cette
//        symétrie pour former des communautés cohérentes. La projection est
//        libérée à la fin (`gds.graph.drop`) — elle occupe de la RAM.
//
//    4a. PAGERANK (centralité) — le score d'un compte est d'autant plus élevé
//        qu'il est pointé par des comptes eux-mêmes bien pointés. C'est de
//        l'influence, pas du simple comptage : être parrainé par un
//        ambassadeur vaut plus qu'être parrainé par un compte isolé.
//        Sur ce jeu de données, le compte #100 sort à ~25, soit ~13× le second.
//
//    4b. LOUVAIN (communautés) — regroupe les comptes en maximisant la
//        MODULARITÉ : beaucoup de liens à l'intérieur d'un groupe, peu entre
//        les groupes. Le nombre de communautés n'est PAS fixé à l'avance,
//        l'algorithme le découvre. On remonte ici leur taille.
//
//  AVANTAGE NEO4J (vs relationnel)
//    - En SQL : rien de tout cela n'existe. Il faudrait EXPORTER le graphe vers
//      Python/Spark (networkx, GraphX), calculer ailleurs, puis réimporter les
//      scores — une chaîne ETL à maintenir, avec des données déjà périmées.
//      Ici : même base, même session, données fraîches, ~50 algorithmes GDS.
//    - Le couple projection en mémoire / graphe transactionnel sur disque
//      permet de faire tourner l'analytique lourde SANS pénaliser les
//      requêtes opérationnelles (démos 1 à 3).
//
//  RECOUPEMENT AVEC LA REQUÊTE #3
//    Le compte #100, détecté comme super-parrain par la requête #3, est aussi
//    le nœud le plus central au PageRank : la fraude structurelle produit une
//    signature d'influence artificielle. Deux approches indépendantes
//    convergent vers le même compte.
// ============================================================================

// Projection en mémoire du graphe de parrainage (non orienté pour la détection
// de communautés)
CALL gds.graph.drop('social', false) YIELD graphName;
CALL gds.graph.project('social', 'User', {REFERRED: {orientation: 'UNDIRECTED'}})
YIELD graphName, nodeCount, relationshipCount;

// --- 4a) PageRank : riders les plus centraux -------------------------------
CALL gds.pageRank.stream('social')
YIELD nodeId, score
RETURN gds.util.asNode(nodeId).id AS user, round(score * 1000) / 1000.0 AS pagerank
ORDER BY pagerank DESC
LIMIT 10;

// --- 4b) Louvain : communautés de parrainage -------------------------------
CALL gds.louvain.stream('social')
YIELD nodeId, communityId
RETURN communityId AS communaute, count(*) AS taille
ORDER BY taille DESC
LIMIT 10;

CALL gds.graph.drop('social', false) YIELD graphName;
