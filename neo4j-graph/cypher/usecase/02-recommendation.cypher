// ============================================================================
//  Partie 4 — Requête critique #2 : RECOMMANDATION (filtrage collaboratif)
// ============================================================================
//
//  QUESTION MÉTIER
//    « Quels champions proposer au rider #1, qu'il n'a jamais pris, mais que
//      des riders AU PROFIL SEMBLABLE plébiscitent ? »
//    C'est du filtrage collaboratif : on ne connaît rien du rider (pas de
//    profil déclaré, pas de ML) — on déduit ses goûts de son voisinage.
//
//  CE QU'ON MET EN EXERGUE
//    Le raisonnement métier et le motif de graphe sont LA MÊME PHRASE :
//      « moi -> mes courses -> mes champions <- leurs courses <- riders comme moi »
//    Cette chaîne de 4 sauts s'écrit littéralement dans le MATCH. Aucune
//    traduction mentale vers des jointures : le dessin EST la requête.
//
//  LECTURE DE LA REQUÊTE (2 étapes)
//    Étape 1 — trouver les PAIRS.
//      Partant du rider #1, on descend vers ses Trips, remonte vers les
//      Drivers, puis on REDESCEND côté autres riders. Un rider atteint par ce
//      chemin a forcément pris au moins un champion en commun avec moi.
//      `count(DISTINCT d)` = nombre de champions partagés = score de
//      similarité. On garde les 25 pairs les plus proches (LIMIT 25) : c'est
//      le point de contrôle du coût — on n'explore jamais tout le graphe.
//
//    Étape 2 — recommander.
//      On repart de ces 25 pairs vers TOUS les champions qu'ils utilisent, et
//      on élimine ceux que je connais déjà avec `NOT EXISTS { motif }` — un
//      anti-motif, l'équivalent lisible du `NOT IN (sous-requête)` SQL.
//      `count(*)` compte les OCCURRENCES : un champion pris 3 fois par un pair
//      et 2 fois par un autre marque 5. Un champion plébiscité souvent pèse
//      donc plus qu'un champion pris une fois — c'est voulu. On départage les
//      ex æquo par la note du champion.
//
//  AVANTAGE NEO4J (vs relationnel)
//    - En SQL : 4 à 5 auto-jointures sur la table `trips` (20 000 lignes),
//      plus un `NOT IN` corrélé. La requête devient illisible et son coût
//      croît avec la TAILLE DE LA TABLE, pas avec l'activité du rider.
//    - Ici la traversée est LOCALE : on ne touche que le voisinage du rider
//      cible. `PROFILE` donne ~57 700 db hits pour un graphe de 114 000
//      relations — et surtout, ce chiffre dépend du nombre de courses du
//      rider, pas du volume total de la base.
//    - Conséquence produit : la requête reste compatible temps réel (à la
//      commande), là où l'équivalent SQL finirait en batch nocturne.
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
