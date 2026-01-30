# SSZ Type Definitions

This directory contains the SSZ (Simple Serialize) type definitions used by the Engine REST API.

## Overview

All request and response bodies are SSZ-encoded. This spec defines Engine API-specific types while referencing existing types from [consensus-specs](https://github.com/ethereum/consensus-specs) where possible.

## Type Hierarchy

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              PRIMITIVES                                      │
├─────────────────────────────────────────────────────────────────────────────┤
│  PayloadId (Bytes8)      ExecutionAddress (Bytes20)    Hash32/Root (Bytes32)│
│  Uint64                  Uint256                       Bytes32               │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           CORE CONTAINERS                                    │
├──────────────────────────┬──────────────────────────┬───────────────────────┤
│     ForkchoiceState      │     PayloadStatus        │   PayloadAttributesV3 │
│  ├─ head_block_hash      │  ├─ status (enum)        │  ├─ timestamp         │
│  ├─ safe_block_hash      │  ├─ latest_valid_hash_*  │  ├─ prev_randao       │
│  └─ finalized_block_hash │  └─ validation_error     │  ├─ suggested_fee_*   │
│                          │                          │  ├─ withdrawals       │
│                          │                          │  └─ parent_beacon_*   │
└──────────────────────────┴──────────────────────────┴───────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                         REQUEST CONTAINERS                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│  NewPayloadRequest                    ForkchoiceUpdatedRequest               │
│  ├─ execution_payload (ref)           ├─ forkchoice_state                    │
│  ├─ expected_blob_versioned_hashes    ├─ payload_attributes_present          │
│  ├─ parent_beacon_block_root          └─ payload_attributes                  │
│  └─ execution_requests                                                       │
├─────────────────────────────────────────────────────────────────────────────┤
│  GetPayloadBodiesByHashRequest        GetPayloadBodiesByRangeRequest         │
│  └─ block_hashes                      ├─ start                               │
│                                       └─ count                               │
├─────────────────────────────────────────────────────────────────────────────┤
│  GetBlobsRequest                                                             │
│  └─ versioned_hashes                                                         │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                        RESPONSE CONTAINERS                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│  ForkchoiceUpdatedResponse            GetPayloadResponse                     │
│  ├─ payload_status                    ├─ execution_payload (ref)             │
│  ├─ payload_id_present                ├─ block_value                         │
│  └─ payload_id                        ├─ blobs_bundle                        │
│                                       ├─ should_override_builder             │
│                                       └─ execution_requests                  │
├─────────────────────────────────────────────────────────────────────────────┤
│  GetPayloadBodiesResponse             GetBlobsResponse                       │
│  └─ bodies: List[Maybe...]            └─ blobs: List[Maybe...]               │
├─────────────────────────────────────────────────────────────────────────────┤
│  ClientVersionResponse                CapabilitiesRequest / Response         │
│  └─ versions: List[ClientVersion]     └─ supported_endpoints                 │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                          BLOB TYPES                                          │
├─────────────────────────────────────────────────────────────────────────────┤
│  BlobsBundleV1                        BlobAndProofV1                         │
│  ├─ commitments: List[KZGCommitment]  ├─ blob (131072 bytes)                 │
│  ├─ proofs: List[KZGProof]            └─ proof (48 bytes)                    │
│  └─ blobs: List[Blob]                                                        │
├─────────────────────────────────────────────────────────────────────────────┤
│  MaybeBlobAndProof                    MaybeExecutionPayloadBody              │
│  ├─ present: bool                     ├─ present: bool                       │
│  └─ blob_and_proof                    └─ body                                │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                    REFERENCED FROM CONSENSUS-SPECS                           │
├─────────────────────────────────────────────────────────────────────────────┤
│  ExecutionPayload         Withdrawal           Blob                          │
│  Transaction              KZGCommitment        KZGProof                      │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Type Categories

### Primitives

| Type | Size | Description |
|------|------|-------------|
| `PayloadId` | 8 bytes | Identifier for payload being built |
| `ExecutionAddress` | 20 bytes | Ethereum address |
| `Hash32` / `Root` | 32 bytes | Block hash, Merkle root |
| `Bytes32` | 32 bytes | Generic 32-byte value |
| `Uint64` | 8 bytes | 64-bit unsigned integer (little-endian) |
| `Uint256` | 32 bytes | 256-bit unsigned integer (little-endian) |

### Status Types

| Type | Description |
|------|-------------|
| `PayloadStatusCode` | Enum: VALID(0), INVALID(1), SYNCING(2), ACCEPTED(3) |
| `PayloadStatus` | Status with optional latest valid hash and error message |
| `ForkchoiceState` | Head, safe, and finalized block hashes |

### Payload Types

| Type | Description |
|------|-------------|
| `PayloadAttributesV3` | Parameters for building a new payload (Deneb/Prague) |
| `ExecutionPayloadBody` | Transactions + withdrawals (for historical sync) |

### Request/Response Types

| Type | Endpoint |
|------|----------|
| `NewPayloadRequest` | POST /payloads |
| `ForkchoiceUpdatedRequest` | POST /forkchoice |
| `ForkchoiceUpdatedResponse` | POST /forkchoice |
| `GetPayloadResponse` | GET /payloads/{id} |
| `GetPayloadBodiesByHashRequest` | POST /payloads/bodies/by-hash |
| `GetPayloadBodiesByRangeRequest` | POST /payloads/bodies/by-range |
| `GetPayloadBodiesResponse` | POST /payloads/bodies/* |
| `GetBlobsRequest` | POST /blobs |
| `GetBlobsResponse` | POST /blobs |
| `ClientVersion` | POST /client/version (request body) |
| `ClientVersionResponse` | POST /client/version (response) |
| `CapabilitiesRequest` | POST /capabilities (request body) |
| `CapabilitiesResponse` | POST /capabilities (response) |

### Blob Types

| Type | Size | Description |
|------|------|-------------|
| `Blob` | 131,072 bytes | Blob data (4096 field elements × 32 bytes) |
| `KZGCommitment` | 48 bytes | BLS12-381 G1 point |
| `KZGProof` | 48 bytes | BLS12-381 G1 point |
| `BlobsBundleV1` | Variable | Commitments, proofs, and blobs |
| `BlobAndProofV1` | 131,120 bytes | Single blob with its proof |

## Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `MAX_BLOBS_PER_BLOCK` | 9 | Maximum blobs per block (Pectra) |
| `MAX_TRANSACTIONS_PER_PAYLOAD` | 1,048,576 | Maximum transactions per payload |
| `MAX_WITHDRAWALS_PER_PAYLOAD` | 16 | Maximum withdrawals per payload |
| `MAX_BYTES_PER_TRANSACTION` | 1,073,741,824 | Maximum bytes per transaction (1GB) |
| `MAX_PAYLOAD_BODIES_REQUEST` | 32 | Maximum bodies per request |
| `MAX_BLOBS_REQUEST` | 128 | Maximum blobs per getBlobs request |
| `MAX_ERROR_LENGTH` | 1,024 | Maximum validation error length |
| `MAX_EXECUTION_REQUESTS` | 16 | Maximum EIP-7685 requests |
| `MAX_ENDPOINT_NAME` | 64 | Maximum endpoint name length |
| `MAX_ENDPOINTS` | 64 | Maximum endpoints in capabilities |
| `MAX_CLIENT_VERSIONS` | 4 | Maximum client versions in response |

## Encoding Examples

### Fixed-Size Container (ForkchoiceState)

```
ForkchoiceState {
    head_block_hash:      [32 bytes]
    safe_block_hash:      [32 bytes]  
    finalized_block_hash: [32 bytes]
}
Total: 96 bytes (no offsets, all fixed)

Example (hex):
0x1234...5678  // head_block_hash (32 bytes)
  abcd...ef01  // safe_block_hash (32 bytes)
  dead...beef  // finalized_block_hash (32 bytes)
```

### Variable-Size Container (PayloadStatus)

```
PayloadStatus {
    status: uint8                                    // 1 byte
    latest_valid_hash_present: bool                  // 1 byte
    latest_valid_hash: Hash32                        // 32 bytes
    validation_error: List[byte, MAX_ERROR_LENGTH]   // variable
}

Layout:
[0]      status (1 byte)
[1]      latest_valid_hash_present (1 byte)
[2-33]   latest_valid_hash (32 bytes)
[34-37]  offset to validation_error (4 bytes) = 38
[38+]    validation_error bytes

Example (VALID status, no error):
0x00                              // status = VALID
  01                              // latest_valid_hash_present = true
  abcd...1234                     // latest_valid_hash (32 bytes)
  26000000                        // offset = 38 (little-endian)
                                  // validation_error = empty (0 bytes)
```

### List Encoding

```
List[Hash32, 6] with 3 elements:

Layout:
[0-3]   offset to list data = 4 (little-endian)
[4+]    3 × 32 bytes = 96 bytes of hashes

Example:
0x04000000          // offset = 4
  1111...1111       // hash 0 (32 bytes)
  2222...2222       // hash 1 (32 bytes)
  3333...3333       // hash 2 (32 bytes)
```

## Optional Field Pattern

SSZ lacks native optionals. This spec uses explicit presence flags:

```python
# Pattern for optional fields:
class ContainerWithOptional(Container):
    required_field: uint64
    optional_field_present: bool      # True if optional_field is meaningful
    optional_field: SomeType          # Ignored if not present (contains zeros)
```

**Benefits:**
- No SSZ Union complexity
- Explicit in wire format
- Compatible with all SSZ libraries
- Clear semantics in code

## Files

- [types.md](types.md) - Full Python-style type definitions with size calculations

## References

- [SSZ Specification](https://github.com/ethereum/consensus-specs/blob/dev/ssz/simple-serialize.md)
- [Consensus Specs Types](https://github.com/ethereum/consensus-specs/tree/dev/specs)
