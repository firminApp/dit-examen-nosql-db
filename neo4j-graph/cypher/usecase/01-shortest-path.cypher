// ============================================================================
//  Partie 4 — Requête critique #1 : PLUS COURT CHEMIN entre deux zones
//
//  Pourquoi le graphe ? En SQL, le plus court chemin exige des jointures
//  récursives (CTE) coûteuses et illisibles. En Cypher, c'est une primitive.
//
//  Source et cible sont dans le MÊME pays (le réseau routier est connexe par
//  pays) : zones 0 et 8 -> toutes deux 'BJ' (id % 4 == 0).
// ============================================================================

// --- 1a) Plus court chemin en NOMBRE DE SAUTS (Cypher natif) ---------------
MATCH (s:Zone {id: 0}), (t:Zone {id: 8}),
      p = shortestPath((s)-[:ROAD_TO*..15]->(t))
RETURN [n IN nodes(p) | n.name] AS itineraire,
       length(p)                 AS nb_sauts;

// --- 1b) Plus court chemin PONDÉRÉ par le temps (GDS — Dijkstra) -----------
// Projection en mémoire du sous-graphe des routes
CALL gds.graph.drop('roads', false) YIELD graphName;
CALL gds.graph.project('roads', 'Zone', {ROAD_TO: {properties: 'time_min'}})
YIELD graphName, nodeCount, relationshipCount;

MATCH (s:Zone {id: 0}), (t:Zone {id: 8})
CALL gds.shortestPath.dijkstra.stream('roads', {
  sourceNode: id(s),
  targetNode: id(t),
  relationshipWeightProperty: 'time_min'
})
YIELD totalCost, nodeIds
RETURN totalCost AS temps_total_min,
       [nid IN nodeIds | gds.util.asNode(nid).name] AS itineraire_optimal;

CALL gds.graph.drop('roads', false) YIELD graphName;
