#!/bin/bash

# Formulaire d'inscription avec PostgreSQL
# Lance le webservice + base de données dans Docker

set -e

cd "$(dirname "$0")/webservice"

echo "====================================="
echo "  Inscription - PostgreSQL + Delphi  "
echo "====================================="
echo ""

# Vérifier Docker
if ! command -v docker &> /dev/null; then
    echo "Erreur: Docker n'est pas installé."
    exit 1
fi

if ! docker info &> /dev/null; then
    echo "Erreur: Docker n'est pas démarré."
    exit 1
fi

# Arrêter les anciens conteneurs
echo "[1/3] Nettoyage..."
docker-compose down 2>/dev/null || true

echo ""
echo "[2/3] Construction et démarrage..."
docker-compose up --build -d

echo ""
echo "[3/3] Attente de PostgreSQL..."
sleep 5

echo ""
echo "====================================="
echo "  Application démarrée !             "
echo "====================================="
echo ""
echo "  Formulaire: http://localhost:8080/"
echo "  API Users:  http://localhost:8080/api/users"
echo "  API Status: http://localhost:8080/api/status"
echo ""
echo "  PostgreSQL: localhost:5432"
echo "    User: delphi"
echo "    Pass: delphi123"
echo "    DB:   delphi_db"
echo ""
echo "Commandes utiles:"
echo "  Logs:   docker-compose logs -f"
echo "  Stop:   docker-compose down"
echo "  DB CLI: docker exec -it delphi-postgres psql -U delphi -d delphi_db"
echo "====================================="

# Ouvrir le navigateur (macOS)
if command -v open &> /dev/null; then
    sleep 2
    open "http://localhost:8080/"
fi
