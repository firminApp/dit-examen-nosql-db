// ============================================================================
//  Partie 3 — Vérification après la transaction en échec (script 02)
//  Le solde de W-A doit être INCHANGÉ (800) : preuve que la transaction en
//  échec a été intégralement annulée (atomicité).
// ============================================================================
MATCH (w:Wallet {id: 'W-A'}) RETURN w.id AS portefeuille, w.balance AS solde;
