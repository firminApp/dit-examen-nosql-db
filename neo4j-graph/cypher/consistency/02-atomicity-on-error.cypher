// ============================================================================
//  Partie 3 — Cohérence & transactions ACID (2/2) : ATOMICITÉ SUR ERREUR
//
//  Démonstration la plus parlante de l'atomicité : une transaction qui débite
//  A puis exécute une opération ILLÉGALE (doublon d'id, violation de contrainte)
//  est ENTIÈREMENT annulée par le moteur — le débit n'est jamais appliqué.
//
//  >>> L'ERREUR affichée ci-dessous est ATTENDUE et voulue. <<<
//  La vérification (script 03) prouvera que le solde de A est resté inchangé.
// ============================================================================

:begin
MATCH (a:Wallet {id: 'W-A'}) SET a.balance = a.balance - 100;
CREATE (:Wallet {id: 'W-A'});    // viole wallet_id -> échec => rollback intégral
:commit
