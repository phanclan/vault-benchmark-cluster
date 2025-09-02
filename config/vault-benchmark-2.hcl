# Vault Raft Cluster Benchmark Configuration - Container 2
# Note: vault_addr and vault_token are set via environment variables by the benchmark script
duration = "90s"
cleanup = true
workers = 120

# Diverse workload for cluster testing
test "kvv2_read" "cluster_secret_reads" {
    weight = 40
    config {
        numkvs = 1000
    }
}

test "kvv2_write" "cluster_secret_writes" {
    weight = 20
    config {
        numkvs = 1000
        kvsize = 1000
    }
}

test "pki_issue" "cluster_pki_issue" {
    weight = 15
    config {
        setup_delay = "2s"
        root_ca {
            common_name = "cluster.test Root Authority 2"
            key_type = "ed25519"
        }
        intermediate_csr {
            common_name = "cluster.test Intermediate Authority 2"
            key_type = "ed25519"
        }
        role {
            ttl = "24h"
            no_store = true
            generate_lease = false
        }
    }
}

test "transit_encrypt" "cluster_transit_encrypt" {
    weight = 15
    config {
        payload_len = 128
        context_len = 32
        keys {
            convergent_encryption = false
            derived = false
            type = "aes256-gcm96"
        }
    }
}

test "transit_decrypt" "cluster_transit_decrypt" {
    weight = 7
    config {
        payload_len = 128
    }
}

test "approle_auth" "cluster_approle_auth" {
    weight = 3
    config {
        role {
            role_name = "cluster-benchmark-role-2"
            token_ttl = "2m"
        }
    }
}