// ============================================================================
//  Partie 4 — Requête critique #2 : RECOMMANDATION (filtrage collaboratif)
//
//  "Les champions plébiscités par des riders qui vous ressemblent."
//  Le graphe exprime nativement le raisonnement : rider -> trip -> driver
//  <- trip <- rider similaire. Impossible à écrire aussi simplement en SQL.
// ============================================================================

// Rider cible : id = 1
MATCH (me:User {id: 1})-[:REQUESTED]->(:Trip)-[:SERVED_BY]->(d:Driver)
      <-[:SERVED_BY]-(:Trip)<-[:REQUESTED]-(peer:User)
WHERE peer <> me
WITH me, peer, count(DISTINCT d) AS champions_communs
ORDER BY champions_communs DESC
LIMIT 25                                   // les 25 riders les plus similaires

// Champions utilisés par ces pairs, que le rider cible n'a jamais pris
MATCH (peer)-[:REQUESTED]->(:Trip)-[:SERVED_BY]->(reco:Driver)
WHERE NOT EXISTS {
  (me)-[:REQUESTED]->(:Trip)-[:SERVED_BY]->(reco)
}
RETURN reco.id       AS champion_recommande,
       reco.vehicle  AS vehicule,
       reco.rating   AS note,
       count(*)      AS score_recommandation
ORDER BY score_recommandation DESC, note DESC
LIMIT 10;
