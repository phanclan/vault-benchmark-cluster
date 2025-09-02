#!/bin/bash

# Vault Parallel Benchmark Runner Script
set -e

echo "🚀 Running Parallel Vault Benchmark..."

# Set default values for environment variables
export VAULT_ADDR=${VAULT_ADDR:-http://vault-lb:8100}
export DURATION=${DURATION:-90s}
export WORKERS=${WORKERS:-120}

# Load credentials if available
if [ -f "vault-credentials.txt" ]; then
    ROOT_TOKEN=$(grep "Root Token:" vault-credentials.txt | cut -d' ' -f3-)
    export VAULT_TOKEN=$ROOT_TOKEN
    echo "✅ Loaded token from vault-credentials.txt"
else
    echo "⚠️  Warning: vault-credentials.txt not found. Make sure VAULT_TOKEN is set."
fi

# Update HCL files with current environment variables
echo "🔧 Updating benchmark configurations with environment variables..."
sed -i '' "s/duration = \"[^\"]*\"/duration = \"$DURATION\"/" config/vault-benchmark.hcl
sed -i '' "s/workers = [0-9]*/workers = $WORKERS/" config/vault-benchmark.hcl
sed -i '' "s/duration = \"[^\"]*\"/duration = \"$DURATION\"/" config/vault-benchmark-2.hcl
sed -i '' "s/workers = [0-9]*/workers = $WORKERS/" config/vault-benchmark-2.hcl

# Display current configuration
echo ""
echo "📊 Parallel Benchmark Configuration:"
echo "  VAULT_ADDR: ${VAULT_ADDR}"
echo "  DURATION: ${DURATION}"
echo "  WORKERS: ${WORKERS} per container (${WORKERS}x2 = $((WORKERS*2)) total)"
echo "  TOKEN: ${VAULT_TOKEN:0:10}..."
echo ""

# Run both benchmark containers in parallel
echo "🚀 Starting parallel benchmarks..."
echo "   Container 1: vault-benchmark (${WORKERS} workers, role: cluster-benchmark-role)"
echo "   Container 2: vault-benchmark-2 (${WORKERS} workers, role: cluster-benchmark-role-2)"
echo "   Total Load: $((WORKERS*2)) workers"
echo ""

docker-compose --profile benchmark up --detach vault-benchmark vault-benchmark-2

echo "⏳ Waiting for benchmarks to complete..."

# Wait for both containers to finish
while docker ps --format "table {{.Names}}" | grep -q "vault-benchmark"; do
    sleep 5
    echo "   ⏱️  Benchmarks still running..."
done

echo ""
echo "📊 Results from vault-benchmark:"
docker logs vault-benchmark | grep -E "(Target:|op |cluster_)"

echo ""
echo "📊 Results from vault-benchmark-2:"
docker logs vault-benchmark-2 | grep -E "(Target:|op |cluster_)"

echo ""
echo "✅ Parallel benchmark complete!"