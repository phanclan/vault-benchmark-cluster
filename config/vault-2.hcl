api_addr = "http://vault-2:8200"
cluster_addr = "http://vault-2:8201"
cluster_name = "vault-cluster"

ui = true

listener "tcp" {
  address = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  tls_disable = true
}

storage "raft" {
  path = "/vault/data"
  node_id = "vault-2"
  
  retry_join {
    leader_api_addr = "http://vault-1:8200"
  }
  retry_join {
    leader_api_addr = "http://vault-2:8200"
  }
  retry_join {
    leader_api_addr = "http://vault-3:8200"
  }
}

log_level = "INFO"
raw_storage_endpoint = true
disable_mlock = true

# Enable metrics for monitoring
telemetry {
  disable_hostname = true
  prometheus_retention_time = "12h"
}