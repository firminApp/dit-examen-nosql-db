// Compteurs du graphe (make status)
MATCH (n)
RETURN labels(n)[0] AS label, count(*) AS noeuds
ORDER BY noeuds DESC;

MATCH ()-[r]->()
RETURN type(r) AS relation, count(*) AS aretes
ORDER BY aretes DESC;
