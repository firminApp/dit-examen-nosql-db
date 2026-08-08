// ============================================================================
//  Partie 4 — Requête critique #3 : DÉTECTION DE FRAUDE (motifs de graphe)
// ============================================================================
//
//  QUESTION MÉTIER
//    « Qui abuse du programme de parrainage ? »
//    Chaque parrainage validé coûte un bonus à UrbanMove. Le fraudeur crée des
//    faux comptes et se parraine lui-même, en boucle.
//
//  CE QU'ON MET EN EXERGUE
//    La fraude n'est PAS dans les lignes, elle est dans la FORME du réseau.
//    Aucun compte pris isolément n'est anormal : c'est leur agencement
//    (un cycle, une étoile, un appareil partagé) qui trahit. Trois angles
//    d'attaque complémentaires, du plus « graphe » au plus classique :
//
//  LECTURE DE LA REQUÊTE
//    3a. ANNEAUX DE PARRAINAGE — le motif le plus purement graphe.
//        `(u)-[:REFERRED*2..8]->(u)` : on part d'un compte et on cherche un
//        chemin de 2 à 8 parrainages qui REVIENT au même nœud. La variable `u`
//        apparaît des deux côtés de la flèche : c'est ça, la détection de
//        cycle — une seule ligne. On remonte la taille de l'anneau et la liste
//        des comptes impliqués, directement exploitable par le service risque.
//        (Le jeu de données injecte volontairement l'anneau 0->1->...->7->0.)
//
//    3b. COMPTES LIÉS PAR UN APPAREIL — le pivot par attribut.
//        Regroupement sur `device_id`, alerte au-delà de 5 comptes. Nuance :
//        ce point précis est aussi bien traité en SQL (GROUP BY / HAVING).
//        Sa valeur ici est d'être CROISABLE instantanément avec la topologie
//        de 3a — même base, même requête, même passage.
//
//    3c. SUPER-PARRAINS — la densité anormale.
//        Degré sortant > 20 filleuls. En Neo4j le degré d'un nœud est une
//        information locale (liste chaînée de relations attachée au nœud) :
//        on la lit sans scanner la table des parrainages.
//
//  AVANTAGE NEO4J (vs relationnel)
//    - Détecter un cycle en SQL impose une CTE récursive AVEC garde anti-boucle
//      (sinon la requête ne termine pas), matérialisant tous les chemins
//      possibles. En pratique : batch nocturne, voire export vers un outil
//      tiers. Ici c'est une requête en ligne, exécutable à la volée.
//    - Ajouter un nouveau motif de fraude = écrire un nouveau dessin, sans
//      toucher au schéma. Les fraudeurs s'adaptent ; le modèle graphe suit.
//
//  RECOUPEMENT AVEC LA REQUÊTE #4
//    Le compte #100 ressort ici comme super-parrain. Il ressort également en
//    tête du PageRank (requête #4) : deux méthodes indépendantes, sur le même
//    graphe, désignent le même compte.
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
