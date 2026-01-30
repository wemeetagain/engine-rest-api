# SSZ Type Definitions

Complete Python-style SSZ type definitions for the Engine REST API.

## Primitives

```python
# Fixed-size byte arrays
PayloadId = Bytes8           # 8 bytes - Payload identifier
ExecutionAddress = Bytes20   # 20 bytes - Ethereum address
Hash32 = Bytes32            # 32 bytes - Block/transaction hash
Root = Bytes32              # 32 bytes - Merkle root
Bytes32 = Vector[byte, 32]  # 32 bytes - Generic 32-byte value

# Integers (little-endian encoded)
Uint64 = uint64             # 8 bytes
Uint256 = uint256           # 32 bytes

# Sentinel value for optional hashes
ZERO_HASH = 0x0000000000000000000000000000000000000000000000000000000000000000
```

## Constants

All constants are consolidated in `types/constants.yaml`.

```python
# Blob limits
MAX_BLOBS_PER_BLOCK = 9                    # Prague/Pectra (EIP-7691), was 6 in Deneb
MAX_BLOBS_REQUEST = 128                    # Per getBlobs request (minimum)

# Payload limits
MAX_TRANSACTIONS_PER_PAYLOAD = 1048576     # 2^20
MAX_BYTES_PER_TRANSACTION = 1073741824     # 2^30 (1GB)
MAX_WITHDRAWALS_PER_PAYLOAD = 16

# Request limits
MAX_PAYLOAD_BODIES_REQUEST = 32            # Minimum implementations must support
MAX_EXECUTION_REQUESTS = 16                # EIP-7685

# String limits
MAX_ERROR_LENGTH = 1024
MAX_ENDPOINT_NAME = 64
MAX_ENDPOINTS = 64
MAX_CLIENT_VERSIONS = 4

# Recommended timeouts (seconds)
TIMEOUT_NEW_PAYLOAD = 8
TIMEOUT_FORKCHOICE_UPDATED = 8
TIMEOUT_GET_PAYLOAD = 1
TIMEOUT_GET_PAYLOAD_BODIES = 10
TIMEOUT_GET_BLOBS = 1
TIMEOUT_GET_CLIENT_VERSION = 1
TIMEOUT_GET_CAPABILITIES = 1
```

---

## Forkchoice Types

### PayloadStatusCode

```python
class PayloadStatusCode(uint8):
    """Enumerated status code for payload validation results."""
    VALID = 0      # Payload is valid, latest_valid_hash = payload hash
    INVALID = 1    # Payload failed validation, check validation_error
    SYNCING = 2    # EL is syncing, cannot validate yet
    ACCEPTED = 3   # Accepted for processing, not fully validated
```

**Size:** 1 byte (fixed)

**Migration Note:** The JSON-RPC API historically included `INVALID_BLOCK_HASH` (value 4)
which was deprecated in Shanghai and supplanted by `INVALID`. The REST API only uses
values 0-3. EL implementations should return `INVALID` (1) with an appropriate
`validation_error` message for block hash failures.

### ForkchoiceState

```python
class ForkchoiceState(Container):
    """
    Fork choice state from CL to EL.
    
    All hashes must reference blocks known to EL, or ZERO_HASH
    during initial sync when not yet available.
    """
    head_block_hash: Hash32       # Current chain head
    safe_block_hash: Hash32       # Latest justified checkpoint
    finalized_block_hash: Hash32  # Latest finalized block
```

**Size:** 96 bytes (fixed: 3 × 32)

**Field descriptions:**
| Field | Description |
|-------|-------------|
| `head_block_hash` | Block hash the EL should reorganize to |
| `safe_block_hash` | Block unlikely to reorg (justified), zero if none |
| `finalized_block_hash` | Block that will never reorg, zero if none |

### PayloadStatus

```python
class PayloadStatus(Container):
    """
    Result of payload validation.
    
    Uses explicit presence flag instead of Union for optional hash.
    """
    status: PayloadStatusCode                            # Validation result
    latest_valid_hash_present: bool                      # Is hash meaningful?
    latest_valid_hash: Hash32                            # Zero if not present
    validation_error: List[byte, MAX_ERROR_LENGTH]       # Empty if no error
```

**Size:** 38+ bytes (variable due to error message)
- Fixed portion: 1 + 1 + 32 + 4 (offset) = 38 bytes
- Variable portion: 0 to 1024 bytes (error message)

**Field descriptions:**
| Field | Description |
|-------|-------------|
| `status` | VALID, INVALID, SYNCING, or ACCEPTED |
| `latest_valid_hash_present` | True if `latest_valid_hash` is meaningful |
| `latest_valid_hash` | Most recent valid ancestor hash |
| `validation_error` | Human-readable error (empty for VALID/SYNCING/ACCEPTED) |

---

## Payload Types

### Withdrawal (from consensus-specs)

```python
class Withdrawal(Container):
    """
    Validator withdrawal (Capella+).
    
    IMPORTANT: amount is in Gwei, NOT Wei!
    To convert to Wei: amount_wei = amount_gwei * 10^9
    """
    index: uint64                        # Unique withdrawal index
    validator_index: uint64              # Validator making withdrawal
    address: ExecutionAddress            # Recipient address
    amount: uint64                       # Amount in Gwei (not Wei!)
```

**Size:** 44 bytes (fixed: 8 + 8 + 20 + 8)

**Example:**
| Field | Value | Meaning |
|-------|-------|---------|
| `amount` | 32000000000 | 32 ETH (32 × 10^9 Gwei) |

### PayloadAttributesV3

```python
class PayloadAttributesV3(Container):
    """
    Attributes for building a new execution payload.
    Version 3 for Deneb/Prague forks.
    """
    timestamp: uint64                                              # Block timestamp
    prev_randao: Bytes32                                           # RANDAO mix
    suggested_fee_recipient: ExecutionAddress                      # Fee recipient
    withdrawals: List[Withdrawal, MAX_WITHDRAWALS_PER_PAYLOAD]     # Withdrawals to process
    parent_beacon_block_root: Root                                 # EIP-4788
```

**Size:** 76+ bytes (variable due to withdrawals list)
- Fixed portion: 8 + 32 + 20 + 4 (offset) + 32 = 96 bytes offset area
- Actually: 8 + 32 + 20 + 4 + 32 = 96 bytes fixed, then withdrawals

**Field descriptions:**
| Field | Description |
|-------|-------------|
| `timestamp` | Unix timestamp, must be > parent |
| `prev_randao` | RANDAO mix from beacon chain for this slot |
| `suggested_fee_recipient` | Address to receive priority fees |
| `withdrawals` | Validator withdrawals to process (max 16) |
| `parent_beacon_block_root` | Parent beacon block root (EIP-4788) |

### ExecutionPayloadBody

```python
class ExecutionPayloadBody(Container):
    """
    Body of an execution payload for historical sync (V1 - Shanghai).
    Contains only variable-length fields needed for block reconstruction.
    
    NOTE: This is ExecutionPayloadBodyV1 (pre-Prague). It does NOT include
    execution_requests (EIP-7685). For Prague blocks, use GetPayloadResponse
    which includes execution_requests separately.
    """
    transactions: List[Transaction, MAX_TRANSACTIONS_PER_PAYLOAD]
    withdrawals_present: bool                                        # True for Capella+
    withdrawals: List[Withdrawal, MAX_WITHDRAWALS_PER_PAYLOAD]       # Empty if not present
```

**Size:** Variable (transactions + withdrawals)

**Field descriptions:**
| Field | Description |
|-------|-------------|
| `transactions` | List of RLP-encoded transactions |
| `withdrawals_present` | False for pre-Capella blocks |
| `withdrawals` | Withdrawals (empty if pre-Capella) |

**Version Note:** This is the V1 body type used for historical sync of pre-Prague blocks.
Prague blocks include execution requests via `GetPayloadResponse.execution_requests`.

---

## Blob Types

### Blob, KZGCommitment, KZGProof (from consensus-specs)

```python
Blob = Vector[byte, 131072]     # 4096 field elements × 32 bytes
KZGCommitment = Bytes48         # BLS12-381 G1 point
KZGProof = Bytes48              # BLS12-381 G1 point
```

**Sizes:**
| Type | Size |
|------|------|
| `Blob` | 131,072 bytes |
| `KZGCommitment` | 48 bytes |
| `KZGProof` | 48 bytes |

### BlobsBundleV1

```python
class BlobsBundleV1(Container):
    """
    Bundle of blobs with KZG commitments and proofs.
    All three lists have the same length.
    
    MAX_BLOBS_PER_BLOCK = 9 (Prague/Pectra, was 6 in Deneb)
    """
    commitments: List[KZGCommitment, MAX_BLOBS_PER_BLOCK]  # max 9
    proofs: List[KZGProof, MAX_BLOBS_PER_BLOCK]            # max 9
    blobs: List[Blob, MAX_BLOBS_PER_BLOCK]                 # max 9
```

**Size:** 12+ bytes (variable)
- Fixed portion: 4 + 4 + 4 = 12 bytes (three offsets)
- Variable portion: n × (48 + 48 + 131072) = n × 131,168 bytes per blob
- Maximum (9 blobs): 12 + 9 × 131,168 = 1,180,524 bytes

### BlobAndProofV1

```python
class BlobAndProofV1(Container):
    """Single blob with its KZG proof."""
    blob: Blob                   # 131,072 bytes
    proof: KZGProof              # 48 bytes
```

**Size:** 131,120 bytes (fixed)

### MaybeBlobAndProof

```python
class MaybeBlobAndProof(Container):
    """
    Optional blob wrapper for getBlobs response.
    When present=false, blob_and_proof contains zeros.
    """
    present: bool
    blob_and_proof: BlobAndProofV1
```

**Size:** 131,121 bytes (fixed: 1 + 131,120)

---

## Request Types

### NewPayloadRequest

```python
class NewPayloadRequest(Container):
    """Request body for POST /engine/v1/payloads."""
    execution_payload: ExecutionPayload                           # From consensus-specs
    expected_blob_versioned_hashes: List[Hash32, MAX_BLOBS_PER_BLOCK]
    parent_beacon_block_root: Root
    execution_requests: List[Bytes, MAX_EXECUTION_REQUESTS]       # EIP-7685
```

**Size:** Variable (depends on payload)

### ForkchoiceUpdatedRequest

```python
class ForkchoiceUpdatedRequest(Container):
    """
    Request body for POST /engine/v1/forkchoice.
    
    Uses explicit presence flag for optional payload attributes.
    """
    forkchoice_state: ForkchoiceState
    payload_attributes_present: bool              # True to start block building
    payload_attributes: PayloadAttributesV3       # Ignored if not present
```

**Size:** 97+ bytes (variable due to attributes)
- ForkchoiceState: 96 bytes
- presence flag: 1 byte
- PayloadAttributesV3: variable

### GetPayloadBodiesByHashRequest

```python
class GetPayloadBodiesByHashRequest(Container):
    """Request body for POST /engine/v1/payloads/bodies/by-hash."""
    block_hashes: List[Hash32, MAX_PAYLOAD_BODIES_REQUEST]
```

**Size:** 4 + (n × 32) bytes

### GetPayloadBodiesByRangeRequest

```python
class GetPayloadBodiesByRangeRequest(Container):
    """Request body for POST /engine/v1/payloads/bodies/by-range."""
    start: uint64        # Starting block number (inclusive)
    count: uint64        # Number of blocks to retrieve
```

**Size:** 16 bytes (fixed: 8 + 8)

### GetBlobsRequest

```python
class GetBlobsRequest(Container):
    """Request body for POST /engine/v1/blobs."""
    versioned_hashes: List[Hash32, MAX_BLOBS_REQUEST]
```

**Size:** 4 + (n × 32) bytes

---

## Response Types

### ForkchoiceUpdatedResponse

```python
class ForkchoiceUpdatedResponse(Container):
    """
    Response body for POST /engine/v1/forkchoice.
    
    Uses explicit presence flag for optional payload ID.
    """
    payload_status: PayloadStatus
    payload_id_present: bool          # True if payload building started
    payload_id: PayloadId             # Zero if not present
```

**Size:** 47+ bytes (variable due to status)
- PayloadStatus: 38+ bytes
- presence flag: 1 byte
- PayloadId: 8 bytes

### GetPayloadResponse

```python
class GetPayloadResponse(Container):
    """Response body for GET /engine/v1/payloads/{payload_id}."""
    execution_payload: ExecutionPayload
    block_value: uint256                                          # Wei value
    blobs_bundle: BlobsBundleV1
    should_override_builder: bool
    execution_requests: List[Bytes, MAX_EXECUTION_REQUESTS]       # EIP-7685
```

**Size:** Variable (large - contains full payload and blobs)

### MaybeExecutionPayloadBody

```python
class MaybeExecutionPayloadBody(Container):
    """Optional payload body wrapper for bodies response."""
    present: bool
    body: ExecutionPayloadBody        # Ignored if not present
```

**Size:** Variable

### GetPayloadBodiesResponse

```python
class GetPayloadBodiesResponse(Container):
    """Response for payload bodies requests (by-hash and by-range)."""
    bodies: List[MaybeExecutionPayloadBody, MAX_PAYLOAD_BODIES_REQUEST]
```

**Size:** Variable

### GetBlobsResponse

```python
class GetBlobsResponse(Container):
    """Response body for POST /engine/v1/blobs."""
    blobs: List[MaybeBlobAndProof, MAX_BLOBS_REQUEST]
```

**Size:** 4 + (n × 131,121) bytes

---

## Client Types

### ClientVersion

```python
class ClientVersion(Container):
    """
    Client version information.
    
    Used by both CL (in requests) and EL (in responses) to identify themselves.
    POST /engine/v1/client/version accepts a ClientVersion and returns
    ClientVersionResponse, enabling bidirectional version exchange.
    """
    code: List[byte, 4]           # Short code (e.g., "GE", "LH")
    name: List[byte, 64]          # Full name
    version: List[byte, 64]       # Version string
    commit: Bytes4                # Git commit (first 4 bytes)
```

**Size:** 16 + variable (up to 136 bytes max)

**Example codes:**
| Code | Client | Layer |
|------|--------|-------|
| `LH` | Lighthouse | CL |
| `LS` | Lodestar | CL |
| `NB` | Nimbus | CL |
| `TK` | Teku | CL |
| `PM` | Prysm | CL |
| `GR` | Grandine | CL |
| `GE` | Geth | EL |
| `NM` | Nethermind | EL |
| `BU` | Besu | EL |
| `EG` | Erigon | EL |
| `RH` | Reth | EL |

### ClientVersionResponse

```python
class ClientVersionResponse(Container):
    """Response body for POST /engine/v1/client/version."""
    versions: List[ClientVersion, MAX_CLIENT_VERSIONS]
```

**Size:** Variable (typically ~150-200 bytes)

### CapabilitiesRequest

```python
class CapabilitiesRequest(Container):
    """
    Request body for POST /engine/v1/capabilities.
    
    Contains endpoints supported by the CL, enabling bidirectional
    capability exchange matching engine_exchangeCapabilities semantics.
    
    Endpoint names follow format: "METHOD /path"
    Example: "POST /engine/v1/payloads"
    """
    supported_endpoints: List[List[byte, MAX_ENDPOINT_NAME], MAX_ENDPOINTS]
```

**Size:** Variable

### CapabilitiesResponse

```python
class CapabilitiesResponse(Container):
    """
    Response body for POST /engine/v1/capabilities.
    
    Endpoint names follow format: "METHOD /path"
    Example: "POST /engine/v1/payloads"
    """
    supported_endpoints: List[List[byte, MAX_ENDPOINT_NAME], MAX_ENDPOINTS]
```

**Size:** Variable

---

## Size Summary

### Fixed-Size Types

| Type | Size (bytes) |
|------|--------------|
| `PayloadStatusCode` | 1 |
| `ForkchoiceState` | 96 |
| `Withdrawal` | 44 |
| `Blob` | 131,072 |
| `KZGCommitment` | 48 |
| `KZGProof` | 48 |
| `BlobAndProofV1` | 131,120 |
| `MaybeBlobAndProof` | 131,121 |
| `GetPayloadBodiesByRangeRequest` | 16 |
| `PayloadId` | 8 |
| `ExecutionAddress` | 20 |
| `Hash32` / `Root` | 32 |
| `Uint64` | 8 |
| `Uint256` | 32 |

### Variable-Size Types

| Type | Minimum Size | Notes |
|------|--------------|-------|
| `PayloadStatus` | 38 | + error message (0-1024) |
| `PayloadAttributesV3` | 96 | + withdrawals |
| `BlobsBundleV1` | 12 | + 131,168 per blob |
| `GetPayloadResponse` | Large | Full payload + blobs |
| `ForkchoiceUpdatedRequest` | 97 | + attributes |
| `ForkchoiceUpdatedResponse` | 47 | + status error |
