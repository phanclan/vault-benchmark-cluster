#!/bin/bash

# Vault Raft Cluster Setup Script - Single Voter + Non-Voter Performance Standbys
set -e

# Parse command line arguments
NODES=${1:-3}
if [ "$NODES" != "3" ] && [ "$NODES" != "5" ]; then
    echo "❌ Error: Only 3 or 5 nodes supported"
    echo "Usage: $0 [3|5]"
    exit 1
fi

NON_VOTERS=$((NODES - 1))
echo "🚀 Starting Vault Non-Voter Cluster Setup (1 Leader + ${NON_VOTERS} Non-Voting Performance Standbys)..."

echo "⏹️  Stopping any running containers..."
docker-compose down 2>/dev/null || true
docker-compose --profile benchmark down 2>/dev/null || true

# Clean data directories for fresh testing
echo "🧹 Cleaning data directories for fresh start..."
if [ -d "data/vault-1" ]; then
    rm -rf data/vault-1/*
    echo "  ✅ vault-1 data cleaned"
fi
if [ -d "data/vault-2" ]; then
    rm -rf data/vault-2/*
    echo "  ✅ vault-2 data cleaned"
fi
if [ -d "data/vault-3" ]; then
    rm -rf data/vault-3/*
    echo "  ✅ vault-3 data cleaned"
fi
if [ -d "data/vault-4" ]; then
    rm -rf data/vault-4/*
    echo "  ✅ vault-4 data cleaned"
fi
if [ -d "data/vault-5" ]; then
    rm -rf data/vault-5/*
    echo "  ✅ vault-5 data cleaned"
fi

# Recreate data directories and setup HAProxy config
mkdir -p data/vault-{1,2,3,4,5}

# Copy appropriate HAProxy configuration
if [ "$NODES" = "3" ]; then
    echo "📝 Using 3-node HAProxy configuration..."
    cp config/haproxy-3node.cfg config/haproxy.cfg
else
    echo "📝 Using 5-node HAProxy configuration..."
    cp config/haproxy-5node.cfg config/haproxy.cfg
fi

# Start the Vault cluster with non-voter configs
echo "📦 Starting ${NODES}-node Vault cluster with non-voter configurations..."
if [ "$NODES" = "3" ]; then
    docker-compose -f docker-compose.yml -f docker-compose.nonvoter.yml up -d vault-1 vault-2 vault-3 haproxy
else
    docker-compose -f docker-compose.yml -f docker-compose.nonvoter.yml up -d vault-1 vault-2 vault-3 vault-4 vault-5 haproxy
fi

echo "⏳ Waiting for Vault nodes to be ready..."
sleep 15

# Initialize Vault on node 1
echo "🔐 Initializing Vault cluster..."
VAULT_ADDR=http://localhost:8200
export VAULT_ADDR

# Check if already initialized
if docker exec vault-1 vault status 2>/dev/null | grep -q "Initialized.*true"; then
    echo "✅ Vault cluster already initialized"
    # Load existing credentials
    if [ -f "vault-credentials.txt" ]; then
        UNSEAL_KEY=$(grep "Unseal Key:" vault-credentials.txt | cut -d' ' -f3-)
        ROOT_TOKEN=$(grep "Root Token:" vault-credentials.txt | cut -d' ' -f3-)
        export VAULT_TOKEN=$ROOT_TOKEN
    fi
else
    echo "🔑 Initializing new Vault cluster..."
    
    # Initialize with 1 key share and 1 threshold for testing
    INIT_OUTPUT=$(docker exec vault-1 vault operator init -key-shares=1 -key-threshold=1 -format=json)
    
    # Extract keys and token
    UNSEAL_KEY=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[0]')
    ROOT_TOKEN=$(echo $INIT_OUTPUT | jq -r '.root_token')
    
    echo "📝 Saving credentials..."
    echo "Unseal Key: $UNSEAL_KEY" > vault-credentials.txt
    echo "Root Token: $ROOT_TOKEN" >> vault-credentials.txt
    
    echo "🔓 Unsealing vault-1..."
    docker exec vault-1 vault operator unseal $UNSEAL_KEY
    
    # Set root token for operations
    export VAULT_TOKEN=$ROOT_TOKEN
    
    echo "⏳ Waiting for vault-1 to become leader..."
    sleep 5
    
    echo "🔓 Unsealing additional nodes..."
    for i in $(seq 2 $NODES); do
        echo "  - Unsealing vault-$i"
        docker exec vault-$i vault operator unseal $UNSEAL_KEY
    done
    
    echo "⏳ Waiting for nodes to be ready for join..."
    sleep 5
    
    echo "⏳ Waiting for nodes to auto-join as NON-VOTERS..."
    # Nodes will automatically join as non-voters due to retry_join_as_non_voter = true
    sleep 10
fi

echo "📊 Checking cluster status..."
docker exec -e VAULT_TOKEN=$ROOT_TOKEN vault-1 vault operator raft list-peers

echo "🔓 Verifying all nodes are unsealed:"
for i in $(seq 1 $NODES); do
    docker exec vault-$i vault status | grep "Sealed" || echo "vault-$i status check failed"
done

echo "🏥 Comprehensive Health Checks (Non-Voter Cluster)..."

# Wait longer for full cluster stabilization
echo "⏳ Waiting for cluster to fully stabilize..."
sleep 10

# Check 1: Verify all containers are running
echo "🔍 Check 1: Container Status"
if [ "$NODES" = "3" ]; then
    RUNNING_CONTAINERS=$(docker-compose -f docker-compose.yml -f docker-compose.nonvoter.yml ps --services --filter "status=running" | grep -E "^vault-[123]$|^haproxy$" | wc -l | tr -d ' ')
    EXPECTED_CONTAINERS=4
else
    RUNNING_CONTAINERS=$(docker-compose -f docker-compose.yml -f docker-compose.nonvoter.yml ps --services --filter "status=running" | grep -E "^vault-[12345]$|^haproxy$" | wc -l | tr -d ' ')
    EXPECTED_CONTAINERS=6
fi
if [ "$RUNNING_CONTAINERS" -eq "$EXPECTED_CONTAINERS" ]; then
    echo "  ✅ All $EXPECTED_CONTAINERS containers running"
else
    echo "  ❌ Only $RUNNING_CONTAINERS/$EXPECTED_CONTAINERS containers running"
    docker-compose -f docker-compose.yml -f docker-compose.nonvoter.yml ps
    exit 1
fi

# Check 2: Verify all nodes are unsealed and reachable
echo "🔍 Check 2: Vault Node Health"
UNSEALED_COUNT=0
for i in $(seq 1 $NODES); do
    NODE_STATUS=$(docker exec vault-$i vault status 2>/dev/null | grep "Sealed" | awk '{print $2}' || echo "unreachable")
    if [ "$NODE_STATUS" = "false" ]; then
        echo "  ✅ vault-$i: Unsealed and reachable"
        UNSEALED_COUNT=$((UNSEALED_COUNT + 1))
    else
        echo "  ❌ vault-$i: Sealed or unreachable (Status: $NODE_STATUS)"
    fi
done

if [ "$UNSEALED_COUNT" -ne $NODES ]; then
    echo "  ❌ Only $UNSEALED_COUNT/$NODES nodes are unsealed and healthy"
    exit 1
fi

# Check 3: Verify Raft cluster membership and non-voter configuration
echo "🔍 Check 3: Raft Cluster Health (Non-Voter Configuration)"
RAFT_STATUS=$(docker exec -e VAULT_TOKEN=$ROOT_TOKEN vault-1 vault operator raft list-peers 2>/dev/null || echo "raft_failed")
if [ "$RAFT_STATUS" = "raft_failed" ]; then
    echo "  ❌ Cannot query Raft cluster status"
    exit 1
fi

if [ "$NODES" = "3" ]; then
    RAFT_NODES=$(echo "$RAFT_STATUS" | grep -E "vault-[123]" | wc -l | tr -d ' ')
else
    RAFT_NODES=$(echo "$RAFT_STATUS" | grep -E "vault-[12345]" | wc -l | tr -d ' ')
fi

VOTING_NODES=$(echo "$RAFT_STATUS" | grep "true" | wc -l | tr -d ' ')
NON_VOTING_NODES=$(echo "$RAFT_STATUS" | grep "false" | wc -l | tr -d ' ')

if [ "$RAFT_NODES" -eq $NODES ]; then
    echo "  ✅ All $NODES nodes present in Raft cluster"
    echo "  📊 Voting nodes: $VOTING_NODES/$NODES (should be 1)"
    echo "  📊 Non-voting nodes: $NON_VOTING_NODES/$NODES (should be $NON_VOTERS)"
    
    if [ "$VOTING_NODES" -eq 1 ] && [ "$NON_VOTING_NODES" -eq $NON_VOTERS ]; then
        echo "  ✅ Non-voter configuration correct: 1 leader + $NON_VOTERS non-voters"
    else
        echo "  ❌ Non-voter configuration incorrect"
        echo "$RAFT_STATUS"
        exit 1
    fi
else
    echo "  ❌ Only $RAFT_NODES/$NODES nodes in Raft cluster"
    exit 1
fi

# Check 4: HAProxy health and load balancer functionality  
echo "🔍 Check 4: HAProxy Health"
sleep 5  # Extra time for HAProxy to detect all nodes

# Test if HAProxy stats page is accessible
if ! curl -s http://localhost:8090 >/dev/null 2>&1; then
    echo "  ❌ HAProxy stats page not accessible"
    exit 1
fi

HAPROXY_STATUS=$(curl -s http://localhost:8090 | grep -E "(vault-[12345])" | grep -E "(UP|DOWN)" 2>/dev/null || echo "")
if [ -z "$HAPROXY_STATUS" ]; then
    echo "  ❌ Cannot parse HAProxy status"
    exit 1
fi

UP_COUNT=$(echo "$HAPROXY_STATUS" | grep -c "UP" 2>/dev/null || echo "0")
DOWN_COUNT=$(echo "$HAPROXY_STATUS" | grep -c "DOWN" 2>/dev/null || echo "0")

echo "  📊 HAProxy backend status: $UP_COUNT UP, $DOWN_COUNT DOWN"

# For non-voter cluster, all nodes should be UP (leader + performance standbys)
if [ "$UP_COUNT" -lt 1 ]; then
    echo "  ❌ No nodes are UP in HAProxy - load balancer not functional"
    exit 1
elif [ "$UP_COUNT" -eq 5 ]; then
    echo "  ✅ All nodes UP - Performance standbys active"
else
    echo "  ⚠️  Partial cluster: $UP_COUNT/5 nodes UP (may be initializing)"
fi

# Check 5: End-to-end connectivity test
echo "🔍 Check 5: End-to-End Connectivity"
TEST_RESPONSE=$(curl -s -H "X-Vault-Token: $ROOT_TOKEN" http://localhost:8100/v1/sys/health 2>/dev/null || echo "failed")
if echo "$TEST_RESPONSE" | grep -q '"initialized":true'; then
    echo "  ✅ Load balancer connectivity test passed"
else
    echo "  ❌ Load balancer connectivity test failed"
    echo "  🔍 Response: $TEST_RESPONSE"
    exit 1
fi

# Verify Enterprise performance standbys
if echo "$HAPROXY_STATUS" | grep -q "L7OK/473"; then
    echo "  🏢 Enterprise Edition: Performance standbys (non-voters) active"
fi

echo "✅ All health checks passed!"

echo "🎯 Non-Voter Vault cluster is ready!"
echo "📊 Architecture: 1 Voting Leader + 2 Non-Voting Performance Standbys"
echo "💡 Access points:"
echo "  - Vault UI (Node 1): http://localhost:8200/ui"
echo "  - Vault UI (Node 2): http://localhost:8201/ui"  
echo "  - Vault UI (Node 3): http://localhost:8202/ui"
echo "  - Load Balancer: http://localhost:8100"
echo "  - HAProxy Stats: http://localhost:8080"
echo ""
echo "📋 Credentials saved in: vault-credentials.txt"
echo ""
echo "🔬 To run benchmarks:"
echo "  export VAULT_TOKEN=$ROOT_TOKEN"
echo "  ./run-parallel-benchmark.sh"