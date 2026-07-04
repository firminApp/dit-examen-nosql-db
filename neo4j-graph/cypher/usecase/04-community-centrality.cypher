// ============================================================================
//  Partie 4 — Requête critique #4 : COMMUNAUTÉS & CENTRALITÉ (GDS)
//
//  Sur le graphe social de parrainage :
//   - PageRank : quels riders sont les plus "influents" (au cœur du réseau) ?
//   - Louvain  : quelles communautés naturelles se forment ?
//  Ces algorithmes de graphe n'ont pas d'équivalent natif en SQL.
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
