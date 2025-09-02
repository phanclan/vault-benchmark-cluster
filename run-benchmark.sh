#!/bin/bash

# Vault Benchmark Runner Script
set -e

echo "🔬 Running Vault Benchmark..."

# Set default values for environment variables
export VAULT_ADDR=${VAULT_ADDR:-http://vault-lb:8100}
# export VAULT_NAMESPACE=${VAULT_NAMESPACE:-root}  # Commenting out as it may cause segfault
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

# Update HCL file with current environment variables
echo "🔧 Updating benchmark configuration with environment variables..."
sed -i '' "s/duration = \"[^\"]*\"/duration = \"$DURATION\"/" config/vault-benchmark.hcl
sed -i '' "s/workers = [0-9]*/workers = $WORKERS/" config/vault-benchmark.hcl

# Display current configuration
echo ""
echo "📊 Benchmark Configuration:"
echo "  VAULT_ADDR: ${VAULT_ADDR}"
echo "  DURATION: ${DURATION}"
echo "  WORKERS: ${WORKERS}"
echo "  TOKEN: ${VAULT_TOKEN:0:10}..."
echo ""

# Run benchmark
echo "🚀 Starting benchmark..."
docker-compose --profile benchmark up vault-benchmark

echo ""
echo "✅ Benchmark complete!"