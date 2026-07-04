// ============================================================================
//  Partie 4 — Requête critique #3 : DÉTECTION DE FRAUDE (motifs de graphe)
//
//  La fraude au parrainage se cache dans la TOPOLOGIE : cycles de parrainage,
//  comptes liés par un même appareil, densité anormale de filleuls.
//  Ces motifs sont invisibles à une requête relationnelle ligne-à-ligne.
// ============================================================================

// --- 3a) Anneaux de parrainage (cycles) : A -> B -> ... -> A --------------
MATCH path = (u:User)-[:REFERRED*2..8]->(u)
RETURN u.id                          AS point_entree,
       length(path)                  AS taille_anneau,
       [n IN nodes(path) | n.id]     AS comptes_impliques
ORDER BY taille_anneau DESC
LIMIT 10;

// --- 3b) Comptes liés par un même appareil (device sharing) ----------------
MATCH (u:User)
WHERE u.device_id IS NOT NULL
WITH u.device_id AS appareil, collect(u.id) AS comptes, count(*) AS nb
WHERE nb > 5
RETURN appareil,
       nb                 AS nb_comptes_lies,
       comptes[0..12]     AS echantillon
ORDER BY nb DESC;

// --- 3c) "Super-parrains" : densité de filleuls anormalement élevée --------
MATCH (s:User)-[:REFERRED]->(:User)
WITH s, count(*) AS filleuls
WHERE filleuls > 20
RETURN s.id       AS super_parrain,
       s.device_id AS appareil,
       filleuls
ORDER BY filleuls DESC;
