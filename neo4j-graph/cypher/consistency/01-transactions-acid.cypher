// ============================================================================
//  Partie 3 — Cohérence & transactions ACID (1/2) : transfert + rollback manuel
//
//  Neo4j est pleinement TRANSACTIONNEL et ACID :
//   - Atomicité   : une transaction réussit entièrement ou est annulée.
//   - Cohérence   : les contraintes (unicité, existence) sont respectées.
//   - Isolation   : "read-committed" par défaut ; verrous en écriture.
//   - Durabilité  : write-ahead log (transaction log) persisté sur disque.
//
//  À exécuter avec cypher-shell (interprète :begin / :commit / :rollback).
//  Rejouable : les portefeuilles de démonstration sont réinitialisés au début.
// ============================================================================

// Réinitialisation des portefeuilles de démonstration (rejouable)
MATCH (w:Wallet) DETACH DELETE w;
CREATE CONSTRAINT wallet_id IF NOT EXISTS FOR (w:Wallet) REQUIRE w.id IS UNIQUE;

// État initial : A=1000, B=500
CREATE (:Wallet {id: 'W-A', balance: 1000});
CREATE (:Wallet {id: 'W-B', balance: 500});

// --- 1) Transfert ATOMIQUE de 200 (A -> B) dans une transaction explicite ---
:begin
MATCH (a:Wallet {id: 'W-A'}), (b:Wallet {id: 'W-B'})
SET a.balance = a.balance - 200,
    b.balance = b.balance + 200;
:commit

// Vérification : A=800, B=700 (transfert validé)
MATCH (w:Wallet) RETURN w.id AS portefeuille, w.balance AS solde ORDER BY w.id;

// --- 2) ROLLBACK : une transaction annulée ne laisse AUCUNE trace ----------
// On débite A de 100 puis on annule explicitement la transaction.
:begin
MATCH (a:Wallet {id: 'W-A'}) SET a.balance = a.balance - 100;
:rollback

// Vérification : A vaut TOUJOURS 800 (le débit a été annulé)
MATCH (w:Wallet {id: 'W-A'}) RETURN w.id AS portefeuille, w.balance AS solde;
