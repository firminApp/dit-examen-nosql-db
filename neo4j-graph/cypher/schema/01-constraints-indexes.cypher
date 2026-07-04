// ============================================================================
//  Partie 2 — Schéma : contraintes d'unicité & index
//  Neo4j est "schema-optional" : le schéma n'est pas obligatoire, mais les
//  contraintes garantissent l'intégrité et créent implicitement un index de
//  soutien (recherche par identifiant en O(1) logique).
// ============================================================================

// --- Contraintes d'unicité (= clé primaire de chaque label) ---------------
CREATE CONSTRAINT user_id   IF NOT EXISTS FOR (u:User)    REQUIRE u.id   IS UNIQUE;
CREATE CONSTRAINT driver_id IF NOT EXISTS FOR (d:Driver)  REQUIRE d.id   IS UNIQUE;
CREATE CONSTRAINT trip_id   IF NOT EXISTS FOR (t:Trip)    REQUIRE t.id   IS UNIQUE;
CREATE CONSTRAINT zone_id   IF NOT EXISTS FOR (z:Zone)    REQUIRE z.id   IS UNIQUE;
CREATE CONSTRAINT pay_id    IF NOT EXISTS FOR (p:Payment) REQUIRE p.id   IS UNIQUE;

// --- Index secondaires (propriétés fréquemment filtrées) ------------------
CREATE INDEX zone_country  IF NOT EXISTS FOR (z:Zone) ON (z.country);
CREATE INDEX trip_status   IF NOT EXISTS FOR (t:Trip) ON (t.status);
CREATE INDEX trip_type     IF NOT EXISTS FOR (t:Trip) ON (t.trip_type);
CREATE INDEX trip_reqat    IF NOT EXISTS FOR (t:Trip) ON (t.requested_at);
CREATE INDEX user_country  IF NOT EXISTS FOR (u:User) ON (u.country);

// Vérification : liste des contraintes et index créés
SHOW CONSTRAINTS;
SHOW INDEXES;
