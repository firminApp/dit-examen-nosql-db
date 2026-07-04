# ============================================================
#  Makefile — pilotage de l'instance Neo4j (UrbanMove Graph)
#  Master IA — Bases de données NoSQL — Examen (hors MongoDB)
# ============================================================
include .env
export

# cypher-shell exécuté dans le conteneur (format tableau lisible)
CS       = docker compose exec -T neo4j cypher-shell -u $(NEO4J_USER) -p $(NEO4J_PWD) --format verbose
CS_PLAIN = docker compose exec -T neo4j cypher-shell -u $(NEO4J_USER) -p $(NEO4J_PWD) --format plain

.PHONY: help up wait setup schema data \
        usecase demo1 demo2 demo3 demo4 consistency \
        status browser shell logs down destroy

help:
	@echo "Cibles disponibles :"
	@echo "  make setup        Démarre Neo4j + attend la disponibilité + applique le schéma"
	@echo "  make data         Génère le jeu de données ($(NB_TRIPS) trips)"
	@echo "  make usecase      Exécute les 4 requêtes critiques (Partie 4)"
	@echo "    make demo1       Plus court chemin (shortestPath + GDS Dijkstra)"
	@echo "    make demo2       Recommandation (filtrage collaboratif de graphe)"
	@echo "    make demo3       Détection de fraude (motifs de parrainage)"
	@echo "    make demo4       Communautés & centralité (GDS Louvain / PageRank)"
	@echo "  make consistency  Transactions ACID & isolation (Partie 3)"
	@echo "  make status        Compteurs de nœuds/relations + version"
	@echo "  make browser       Rappelle l'URL du Neo4j Browser"
	@echo "  make shell         Ouvre un cypher-shell interactif"
	@echo "  make down          Arrête le conteneur (données conservées)"
	@echo "  make destroy       Supprime conteneur + volumes (RAZ totale)"

up:
	docker compose up -d

# Attend que le healthcheck passe à "healthy"
wait:
	@echo "Attente de la disponibilité de Neo4j..."
	@until [ "$$(docker inspect -f '{{.State.Health.Status}}' urbanmove-neo4j 2>/dev/null)" = "healthy" ]; do \
		printf "." ; sleep 3 ; \
	done ; echo " OK"

setup: up wait schema
	@echo "Neo4j prêt. Browser : http://localhost:7474  (user: $(NEO4J_USER))"

schema:
	$(CS) < cypher/schema/01-constraints-indexes.cypher

data:
	$(CS) -P "nbUsers => $(NB_USERS)" -P "nbDrivers => $(NB_DRIVERS)" \
	      -P "nbZones => $(NB_ZONES)" -P "nbTrips => $(NB_TRIPS)" \
	      < cypher/data/generate-data.cypher

usecase: demo1 demo2 demo3 demo4

demo1:
	$(CS) < cypher/usecase/01-shortest-path.cypher

demo2:
	$(CS) < cypher/usecase/02-recommendation.cypher

demo3:
	$(CS) < cypher/usecase/03-fraud-detection.cypher

demo4:
	$(CS) < cypher/usecase/04-community-centrality.cypher

consistency:
	$(CS) < cypher/consistency/01-transactions-acid.cypher
	@echo ""
	@echo ">>> Démo d'atomicité SUR ERREUR (l'erreur ci-dessous est ATTENDUE) :"
	-$(CS) < cypher/consistency/02-atomicity-on-error.cypher
	@echo ""
	@echo ">>> Vérification : le solde de W-A doit être INCHANGÉ (800) :"
	$(CS) < cypher/consistency/03-verify-after-error.cypher

status:
	$(CS_PLAIN) < cypher/status.cypher

browser:
	@echo "Neo4j Browser : http://localhost:7474"
	@echo "  Bolt        : bolt://localhost:7687"
	@echo "  Utilisateur : $(NEO4J_USER)"

shell:
	docker compose exec neo4j cypher-shell -u $(NEO4J_USER) -p $(NEO4J_PWD)

logs:
	docker compose logs -f --tail=50

down:
	docker compose down

destroy:
	docker compose down -v
