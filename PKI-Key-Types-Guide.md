# HashiCorp Vault PKI Key Types: Performance and Security Guide

This guide covers the different PKI key types available in HashiCorp Vault, their performance characteristics, and recommendations for production environments.

## Key Type Performance Comparison

### Ed25519 (Recommended for Performance)
- **Performance**: Fastest key generation and signing operations
- **Security**: Equivalent to RSA-3072 security level
- **Key Size**: Fixed 256-bit keys (smallest)
- **Compatibility**: Modern systems (2017+), SSH, TLS 1.3

**Benchmark Performance:**
- Excellent signing and verification performance.
- Consistent, fast key generation.

### ECDSA (Recommended for NIST Compliance)
- **Performance**: Fast, second only to Ed25519
- **Security**: NIST-approved curves (P-256, P-384, P-521)
- **Key Size**: 256-521 bits
- **Compatibility**: Universal support, enterprise standards

**Benchmark Performance (P-256):**
- Excellent certificate issuance throughput, significantly faster than RSA.

### RSA (Legacy Compatibility)
- **Performance**: Slowest key generation and signing
- **Security**: Well-established, widely trusted
- **Key Size**: 2048-8192 bits (larger keys = slower)
- **Compatibility**: Universal support

**Benchmark Performance (RSA-4096):**
- Significantly slower signing performance compared to Ed25519 and ECDSA.
- Slower certificate issuance under load.

## HashiCorp's Official Recommendations

> **"If performance and throughput are a necessity, consider using EC keys (including NIST P-curves and Ed25519) instead of RSA."**
> — HashiCorp Vault PKI Documentation

### Production Environment Guidelines

1. **High-Performance Applications**: Use **Ed25519**
   - Web services with high certificate issuance
   - Microservices environments
   - Container orchestration (Kubernetes, etc.)

2. **Enterprise/Compliance Requirements**: Use **ECDSA P-256** or **P-384**
   - Government/defense applications
   - Financial services
   - Healthcare (HIPAA compliance)

3. **Legacy System Integration**: Use **RSA-2048** minimum
   - Older applications requiring RSA
   - Third-party integrations with RSA requirements
   - Gradual migration scenarios

### Security Standards (2024)

| Key Type | Minimum Size | Recommended | Equivalent Security |
|----------|-------------|-------------|-------------------|
| **RSA** | 2048 bits | 3072+ bits | RSA-2048 ≈ 112-bit |
| **ECDSA** | P-256 | P-256/P-384 | P-256 ≈ 128-bit |
| **Ed25519** | Fixed | 256 bits | ≈ 128-bit (RSA-3072) |

## Vault Configuration Examples

### Ed25519 Configuration (Recommended)
```hcl
test "pki_issue" "high_performance_pki" {
    weight = 15
    config {
        root_ca {
            common_name = "High Performance Root CA"
            key_type = "ed25519"  # Fastest option
        }
        intermediate_csr {
            common_name = "High Performance Intermediate CA"
            key_type = "ed25519"  # Consistent performance
        }
        role {
            ttl = "24h"
            no_store = true           # No storage overhead
            generate_lease = false    # No lease overhead
        }
    }
}
```

### ECDSA Configuration (Enterprise)
```hcl
test "pki_issue" "enterprise_pki" {
    weight = 15
    config {
        root_ca {
            common_name = "Enterprise Root CA"
            key_type = "ec"
            key_bits = 256  # P-256 curve
        }
        intermediate_csr {
            common_name = "Enterprise Intermediate CA"  
            key_type = "ec"
            key_bits = 256  # NIST-approved
        }
        role {
            ttl = "168h"  # 1 week
            no_store = false          # Store for compliance
            generate_lease = true     # Lease management
        }
    }
}
```

### RSA Configuration (Legacy)
```hcl
test "pki_issue" "legacy_pki" {
    weight = 15
    config {
        root_ca {
            common_name = "Legacy Compatible Root CA"
            key_type = "rsa"
            key_bits = 2048  # Minimum secure size
        }
        intermediate_csr {
            common_name = "Legacy Compatible Intermediate CA"
            key_type = "rsa"
            key_bits = 2048  # Balance security/performance
        }
        role {
            ttl = "8760h"  # 1 year
            no_store = false          # Full compatibility
            generate_lease = true     # Traditional PKI
        }
    }
}
```

## Performance Impact on Benchmarks

### Certificate Issuance Performance
- **Ed25519**: Highest certificate issuance performance.
- **ECDSA P-256**: Excellent issuance performance, significantly faster than RSA.
- **RSA-2048**: Slower than modern elliptic-curve keys.

### Memory and CPU Usage
- **Ed25519**: Lowest resource consumption
- **ECDSA**: Moderate resource usage
- **RSA**: Highest resource consumption (especially 4096+ bit)

## Migration Recommendations

### Current State Assessment
1. **Existing RSA Infrastructure**: Plan gradual migration to ECDSA/Ed25519
2. **New Deployments**: Start with Ed25519 for maximum performance
3. **Compliance Requirements**: Verify ECDSA approval before migration

### Best Practices
- Use **Ed25519** for internal services and modern applications
- Use **ECDSA P-256** for external-facing services requiring broad compatibility
- Reserve **RSA** only for legacy systems that cannot support ECC
- Always use `no_store = true` and `generate_lease = false` for high-performance scenarios

## Why Our Benchmark Uses Ed25519

The benchmark configuration uses Ed25519 because:

1. **Maximum Performance**: Provides the fastest certificate issuance for benchmarking
2. **Consistent Results**: Predictable performance characteristics
3. **Modern Standard**: Represents current best practices for new deployments  
4. **Resource Efficiency**: Minimal CPU and memory overhead during testing

This gives us the most accurate representation of Vault's peak PKI performance capabilities while using a modern, secure algorithm that customers should consider for their production environments.
