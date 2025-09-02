#!/bin/bash

# Vault Raft Cluster Cleanup Script
set -e

echo "🧹 Cleaning up Vault Raft Cluster..."

# Stop and remove all containers and volumes (including benchmark)
echo "⏹️  Stopping containers and removing volumes..."
docker-compose down -v
docker-compose --profile benchmark down -v

# Remove networks
echo "🌐 Removing networks..."
docker network prune -f

# Remove credentials file
if [ -f "vault-credentials.txt" ]; then
    echo "🔑 Removing credentials file..."
    rm vault-credentials.txt
fi

echo "✅ Cleanup complete!"