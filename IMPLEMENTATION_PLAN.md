# Engine REST API - Implementation Plan

A standalone REST+SSZ specification for the Ethereum Engine API, replacing JSON-RPC with resource-oriented REST and SSZ encoding.

## 1. Project Overview

### Goals
- Full Engine API surface coverage (all methods, latest versions)
- Pure SSZ encoding for requests and responses
- Resource-oriented REST design following best practices
- Path-based versioning (like beacon-apis)
- Reuse existing consensus-specs SSZ types where possible
- HTTP status codes + text for errors (beacon-api style)

### Non-Goals
- Backward compatibility with JSON-RPC
- Supporting older method versions (focus on latest per fork)

---

## 2. Method Surface Analysis

### Current Engine API Methods (by fork)

| Fork | Method | Version | Purpose |
|------|--------|---------|---------|
| Paris | engine_newPayload | V1 | Submit payload for validation |
| Paris | engine_forkchoiceUpdated | V1 | Update fork choice, start block building |
| Paris | engine_getPayload | V1 | Retrieve built payload |
| Common | engine_exchangeCapabilities | - | Exchange supported methods |
| Shanghai | engine_newPayload | V2 | + withdrawals |
| Shanghai | engine_forkchoiceUpdated | V2 | + withdrawals in attributes |
| Shanghai | engine_getPayload | V2 | + blockValue |
| Shanghai | engine_getPayloadBodiesByHash | V1 | Bulk fetch bodies by hash |
| Shanghai | engine_getPayloadBodiesByRange | V1 | Bulk fetch bodies by range |
| Cancun | engine_newPayload | V3 | + blobs, parentBeaconBlockRoot |
| Cancun | engine_forkchoiceUpdated | V3 | + parentBeaconBlockRoot |
| Cancun | engine_getPayload | V3 | + blobsBundle, shouldOverrideBuilder |
| Cancun | engine_getBlobs | V1 | Fetch blobs from pool |
| Prague | engine_newPayload | V4 | + executionRequests |
| Prague | engine_getPayload | V4 | + executionRequests |
| Osaka | engine_getPayload | V5 | BlobsBundleV2 (cell proofs) |
| Osaka | engine_getBlobs | V2 | All-or-nothing with V2 proofs |
| Osaka | engine_getBlobs | V3 | Partial responses with V2 proofs |
| Amsterdam | engine_newPayload | V5 | + blockAccessList, slotNumber |
| Amsterdam | engine_forkchoiceUpdated | V4 | + slotNumber |
| Amsterdam | engine_getPayload | V6 | ExecutionPayloadV4 |

### Latest Versions to Implement (Prague as current mainnet target)

**Core:**
1. `engine_newPayloadV4` → `POST /engine/v1/payloads`
2. `engine_forkchoiceUpdatedV3` → `POST /engine/v1/forkchoice`
3. `engine_getPayloadV4` → `GET /engine/v1/payloads/{payload_id}`

**Supporting:**
4. `engine_getPayloadBodiesByHashV1` → `POST /engine/v1/payloads/bodies/by-hash`
5. `engine_getPayloadBodiesByRangeV1` → `POST /engine/v1/payloads/bodies/by-range`
6. `engine_getBlobsV1` → `POST /engine/v1/blobs`
7. `engine_exchangeCapabilities` → `GET /engine/v1/capabilities`
8. `engine_getClientVersionV1` → `GET /engine/v1/client/version`

---

## 3. REST API Design

### Resource Mapping

```
/engine/v1/
├── payloads                         # Execution payloads
│   ├── POST                         # newPayload - submit for validation
│   ├── /{payload_id}               
│   │   └── GET                      # getPayload - retrieve built payload
│   └── /bodies
│       ├── /by-hash
│       │   └── POST                 # getPayloadBodiesByHash
│       └── /by-range
│           └── POST                 # getPayloadBodiesByRange
├── forkchoice                       # Fork choice management
│   └── POST                         # forkchoiceUpdated
├── blobs                            # Blob pool access
│   └── POST                         # getBlobs (by versioned hashes)
├── client
│   └── /version
│       └── GET                      # getClientVersion
└── capabilities
    └── GET                          # exchangeCapabilities
```

### Endpoint Specifications

#### 3.1 Submit Execution Payload
```
POST /engine/v1/payloads
Content-Type: application/octet-stream
Accept: application/octet-stream

Request Body (SSZ): NewPayloadRequest
Response Body (SSZ): PayloadStatus
```

**NewPayloadRequest** contains:
- `execution_payload`: ExecutionPayloadV3 (SSZ, from consensus-specs)
- `expected_blob_versioned_hashes`: List[Hash32]
- `parent_beacon_block_root`: Root
- `execution_requests`: List[Bytes] (EIP-7685)

#### 3.2 Update Fork Choice
```
POST /engine/v1/forkchoice
Content-Type: application/octet-stream
Accept: application/octet-stream

Request Body (SSZ): ForkchoiceUpdatedRequest
Response Body (SSZ): ForkchoiceUpdatedResponse
```

**ForkchoiceUpdatedRequest** contains:
- `forkchoice_state`: ForkchoiceState
- `payload_attributes`: Optional[PayloadAttributesV3]

**ForkchoiceUpdatedResponse** contains:
- `payload_status`: PayloadStatus
- `payload_id`: Optional[PayloadId]

#### 3.3 Get Built Payload
```
GET /engine/v1/payloads/{payload_id}
Accept: application/octet-stream

Response Body (SSZ): GetPayloadResponse
```

**GetPayloadResponse** contains:
- `execution_payload`: ExecutionPayloadV3
- `block_value`: Uint256
- `blobs_bundle`: BlobsBundleV1
- `should_override_builder`: bool
- `execution_requests`: List[Bytes]

#### 3.4 Get Payload Bodies by Hash
```
POST /engine/v1/payloads/bodies/by-hash
Content-Type: application/octet-stream
Accept: application/octet-stream

Request Body (SSZ): GetPayloadBodiesByHashRequest
Response Body (SSZ): GetPayloadBodiesResponse
```

#### 3.5 Get Payload Bodies by Range
```
POST /engine/v1/payloads/bodies/by-range
Content-Type: application/octet-stream
Accept: application/octet-stream

Request Body (SSZ): GetPayloadBodiesByRangeRequest
Response Body (SSZ): GetPayloadBodiesResponse
```

#### 3.6 Get Blobs
```
POST /engine/v1/blobs
Content-Type: application/octet-stream
Accept: application/octet-stream

Request Body (SSZ): GetBlobsRequest
Response Body (SSZ): GetBlobsResponse
```

#### 3.7 Get Client Version
```
GET /engine/v1/client/version
Accept: application/octet-stream

Response Body (SSZ): ClientVersionResponse
```

#### 3.8 Get Capabilities
```
GET /engine/v1/capabilities
Accept: application/octet-stream

Query Parameters:
- supported: comma-separated list of client-supported endpoints (optional)

Response Body (SSZ): CapabilitiesResponse
```

---

## 4. SSZ Type Definitions

### 4.1 Types to Reuse from consensus-specs

These types already exist in consensus-specs and should be referenced, not redefined:

```python
# From consensus-specs/bellatrix
ExecutionPayload  # Base structure
Transaction       # Opaque bytes (List[byte, MAX_BYTES_PER_TRANSACTION])

# From consensus-specs/capella  
Withdrawal

# From consensus-specs/deneb
ExecutionPayloadV3  # With blobGasUsed, excessBlobGas
Blob
KZGCommitment
KZGProof
BlobSidecar
```

### 4.2 Engine API Specific Types (New SSZ Definitions)

```python
# --- Primitives ---
PayloadId = Bytes8
ExecutionAddress = Bytes20

# --- Forkchoice ---
class ForkchoiceState(Container):
    head_block_hash: Hash32
    safe_block_hash: Hash32
    finalized_block_hash: Hash32

# --- Payload Attributes ---
class PayloadAttributesV1(Container):
    timestamp: uint64
    prev_randao: Bytes32
    suggested_fee_recipient: ExecutionAddress

class PayloadAttributesV2(Container):
    timestamp: uint64
    prev_randao: Bytes32
    suggested_fee_recipient: ExecutionAddress
    withdrawals: List[Withdrawal, MAX_WITHDRAWALS_PER_PAYLOAD]

class PayloadAttributesV3(Container):
    timestamp: uint64
    prev_randao: Bytes32
    suggested_fee_recipient: ExecutionAddress
    withdrawals: List[Withdrawal, MAX_WITHDRAWALS_PER_PAYLOAD]
    parent_beacon_block_root: Root

# --- Payload Status ---
class PayloadStatusCode(uint8):  # Enum
    VALID = 0
    INVALID = 1
    SYNCING = 2
    ACCEPTED = 3

class PayloadStatus(Container):
    status: PayloadStatusCode
    latest_valid_hash_present: bool  # True if hash is meaningful
    latest_valid_hash: Hash32        # Zero hash if not present
    validation_error: List[byte, MAX_ERROR_LENGTH]  # Empty if none

# --- Request/Response Containers ---

# newPayload
class NewPayloadRequest(Container):
    execution_payload: ExecutionPayload
    expected_blob_versioned_hashes: List[Hash32, MAX_BLOBS_PER_BLOCK]
    parent_beacon_block_root: Root
    execution_requests: List[Bytes, MAX_REQUESTS]  # EIP-7685

# forkchoiceUpdated
class ForkchoiceUpdatedRequest(Container):
    forkchoice_state: ForkchoiceState
    payload_attributes_present: bool  # True to initiate block building
    payload_attributes: PayloadAttributesV3  # Ignored if not present

class ForkchoiceUpdatedResponse(Container):
    payload_status: PayloadStatus
    payload_id_present: bool  # True if payload building started
    payload_id: PayloadId     # Zero if not present

# getPayload
class BlobsBundleV1(Container):
    commitments: List[KZGCommitment, MAX_BLOBS_PER_BLOCK]
    proofs: List[KZGProof, MAX_BLOBS_PER_BLOCK]
    blobs: List[Blob, MAX_BLOBS_PER_BLOCK]

class GetPayloadResponse(Container):
    execution_payload: ExecutionPayload
    block_value: uint256
    blobs_bundle: BlobsBundleV1
    should_override_builder: bool
    execution_requests: List[Bytes, MAX_REQUESTS]

# getPayloadBodies
class ExecutionPayloadBody(Container):
    transactions: List[Transaction, MAX_TRANSACTIONS_PER_PAYLOAD]
    withdrawals_present: bool  # True if withdrawals list is meaningful
    withdrawals: List[Withdrawal, MAX_WITHDRAWALS_PER_PAYLOAD]  # Empty if not present

class GetPayloadBodiesByHashRequest(Container):
    block_hashes: List[Hash32, MAX_PAYLOAD_BODIES_REQUEST]

class GetPayloadBodiesByRangeRequest(Container):
    start: uint64
    count: uint64

# For lists of optional items, use wrapper struct
class OptionalExecutionPayloadBody(Container):
    present: bool
    body: ExecutionPayloadBody  # Ignored if not present

class GetPayloadBodiesResponse(Container):
    bodies: List[OptionalExecutionPayloadBody, MAX_PAYLOAD_BODIES_REQUEST]

# getBlobs
class BlobAndProofV1(Container):
    blob: Blob
    proof: KZGProof

class GetBlobsRequest(Container):
    versioned_hashes: List[Hash32, MAX_BLOBS_REQUEST]

# For lists of optional items, use wrapper struct
class OptionalBlobAndProof(Container):
    present: bool
    blob_and_proof: BlobAndProofV1  # Ignored if not present

class GetBlobsResponse(Container):
    blobs: List[OptionalBlobAndProof, MAX_BLOBS_REQUEST]

# client/capabilities
class ClientVersion(Container):
    code: List[byte, 4]   # e.g., "LH" for Lighthouse
    name: List[byte, 64]  # Full client name
    version: List[byte, 64]
    commit: Bytes4

class ClientVersionResponse(Container):
    versions: List[ClientVersion, MAX_CLIENT_VERSIONS]

class CapabilitiesResponse(Container):
    supported_endpoints: List[List[byte, MAX_ENDPOINT_NAME], MAX_ENDPOINTS]
```

### 4.3 Constants

```python
# Limits (align with existing Engine API)
MAX_PAYLOAD_BODIES_REQUEST = 32
MAX_BLOBS_REQUEST = 128
MAX_ERROR_LENGTH = 1024
MAX_ENDPOINT_NAME = 64
MAX_ENDPOINTS = 64
MAX_CLIENT_VERSIONS = 4
MAX_REQUESTS = 16  # EIP-7685 execution requests

# From consensus-specs
MAX_BLOBS_PER_BLOCK = 6  # Deneb
MAX_TRANSACTIONS_PER_PAYLOAD = 1048576
MAX_WITHDRAWALS_PER_PAYLOAD = 16
```

---

## 5. Error Handling

### HTTP Status Codes

| Status | Meaning | JSON-RPC Equivalent |
|--------|---------|---------------------|
| 200 | Success | - |
| 400 | Bad Request (malformed SSZ, invalid params) | -32602 |
| 404 | Resource not found (unknown payload) | -38001 |
| 409 | Conflict (invalid forkchoice state) | -38002 |
| 422 | Unprocessable (invalid payload attributes) | -38003 |
| 413 | Request too large | -38004 |
| 501 | Unsupported fork | -38005 |
| 500 | Internal server error | -32603 |

### Error Response Format

```
HTTP/1.1 4xx/5xx
Content-Type: text/plain

{error_message}
```

Example:
```
HTTP/1.1 404 Not Found
Content-Type: text/plain

Unknown payload: 0x1234567890abcdef
```

---

## 6. Authentication

Reuse JWT authentication from existing Engine API:
- `Authorization: Bearer <jwt_token>`
- Same JWT secret derivation and validation
- Reference: [Engine API Authentication](./authentication.md)

---

## 7. Repository Structure

See [Section 12: Final File Inventory](#12-final-file-inventory) for the complete file listing.

---

## 8. Implementation Phases

### Phase 1: Core Spec (Week 1-2) ✅ COMPLETE
**Deliverables:**
- [x] Root OpenAPI spec with server info, tags
- [x] `POST /payloads` (newPayload)
- [x] `POST /forkchoice` (forkchoiceUpdated)
- [x] `GET /payloads/{id}` (getPayload)
- [x] Core SSZ types (ForkchoiceState, PayloadStatus, PayloadAttributes)
- [x] Error handling definitions

**Files created:**
- `beacon-node-oapi.yaml` - Root OpenAPI 3.1.0 spec
- `apis/payloads/submit.yaml` - POST /payloads endpoint
- `apis/payloads/get.yaml` - GET /payloads/{payload_id} endpoint
- `apis/forkchoice/update.yaml` - POST /forkchoice endpoint
- `types/primitives.yaml` - PayloadId, Hash32, ExecutionAddress, etc.
- `types/forkchoice.yaml` - ForkchoiceState, PayloadStatus, PayloadStatusCode
- `types/payload.yaml` - PayloadAttributesV3, NewPayloadRequest, GetPayloadResponse
- `types/blobs.yaml` - BlobsBundleV1, KZGCommitment, KZGProof
- `params/index.yaml` - PayloadIdParam

### Phase 2: Supporting Endpoints (Week 2-3) ✅ COMPLETE
**Deliverables:**
- [x] `POST /payloads/bodies/by-hash`
- [x] `POST /payloads/bodies/by-range`
- [x] `POST /blobs`
- [x] `GET /client/version`
- [x] `GET /capabilities`
- [x] Supporting SSZ types (ExecutionPayloadBody, BlobAndProof)

**Files created:**
- `apis/payloads/bodies/by-hash.yaml` - POST /payloads/bodies/by-hash endpoint
- `apis/payloads/bodies/by-range.yaml` - POST /payloads/bodies/by-range endpoint
- `apis/blobs/get.yaml` - POST /blobs endpoint
- `apis/client/version.yaml` - GET /client/version endpoint
- `apis/client/capabilities.yaml` - GET /capabilities endpoint
- `types/bodies.yaml` - ExecutionPayloadBody, MaybeExecutionPayloadBody, request/response types
- `types/client.yaml` - ClientVersion, ClientVersionResponse, CapabilitiesResponse
- Updated `types/blobs.yaml` - Added BlobAndProofV1, MaybeBlobAndProof, GetBlobsRequest, GetBlobsResponse
- Updated `beacon-node-oapi.yaml` - Added new paths and schema references

### Phase 3: Documentation & Validation (Week 3-4) ✅ COMPLETE
**Deliverables:**
- [x] Complete README with usage examples
- [x] SSZ type documentation (ssz/README.md, ssz/types.md)
- [x] OpenAPI spec validation (redocly lint passes)
- [x] Example request/response flows
- [x] Mapping document: JSON-RPC ↔ REST

**Files created:**
- `README.md` - Comprehensive project overview with quick start, endpoint table, authentication guide
- `ssz/README.md` - SSZ type overview with hierarchy diagram, encoding examples
- `ssz/types.md` - Full Python-style SSZ type definitions with size calculations
- `examples/newPayload.md` - Submit payload example with all response scenarios
- `examples/forkchoiceUpdated.md` - Fork choice update with/without attributes
- `examples/getPayload.md` - Payload retrieval example
- `examples/workflow.md` - Complete block production workflow from CL perspective
- `tests/validate.sh` - Spec validation script (YAML + OpenAPI + refs)
- `docs/json-rpc-mapping.md` - Complete JSON-RPC to REST migration guide

**OpenAPI fixes applied:**
- Removed invalid `description` fields from media type objects
- Used shared `NotFound` response component in payloads/get.yaml

### Phase 4: Future Fork Support (Post-MVP)
**Deliverables:**
- [ ] Osaka types (BlobsBundleV2, cell proofs)
- [ ] Amsterdam types (ExecutionPayloadV4, slotNumber)
- [ ] Version negotiation strategy
- [ ] Fork-aware endpoint variants

---

## 9. Design Decisions

### 9.1 Why POST for getBlobs?
The `getBlobs` operation takes a list of versioned hashes as input. While semantically a "get" operation, the request body would be too large for query parameters (up to 128 hashes × 32 bytes). POST is appropriate for queries with complex request bodies.

### 9.2 Why SSZ over JSON for errors?
Errors use plain text for simplicity - they're human-readable and small. No need for SSZ overhead on error paths.

### 9.3 Handling Optional Fields (No Union Types)
SSZ doesn't have native optionals. This spec explicitly **avoids Union types** due to:
- SSZ Union complexity and cross-implementation inconsistencies
- Serialization overhead (Union selector bytes)
- Limited tooling support for Union types

**Instead, we use:**
1. **Sentinel values**: Zero hash (`0x00...00`) for optional hash fields
2. **Wrapper structs with `present: bool`**: For complex optional fields

Examples:
```python
# Instead of: latest_valid_hash: Union[None, Hash32]
# We use:
class PayloadStatus(Container):
    status: PayloadStatusCode
    latest_valid_hash_present: bool   # indicates if hash is meaningful
    latest_valid_hash: Hash32         # zero hash if not present
    validation_error: List[byte, MAX_ERROR_LENGTH]

# Instead of: payload_attributes: Union[None, PayloadAttributesV3]
# We use:
class ForkchoiceUpdatedRequest(Container):
    forkchoice_state: ForkchoiceState
    payload_attributes_present: bool  # indicates if attributes should be used
    payload_attributes: PayloadAttributesV3  # zero values if not present
```

This approach:
- Keeps SSZ types simple and portable
- Avoids Union selector overhead
- Makes presence checks explicit in the type definition
- Works well with all SSZ libraries

### 9.4 Version Strategy
- Path versioning (`/v1/`, `/v2/`) for breaking changes
- Fork-specific types handled via SSZ Union when needed
- Capabilities endpoint enables discovery of supported features

---

## 10. References

- [Engine API Specification](https://github.com/ethereum/execution-apis/tree/main/src/engine)
- [Beacon APIs](https://github.com/ethereum/beacon-apis)
- [Consensus Specs SSZ](https://github.com/ethereum/consensus-specs/tree/dev/ssz)
- [EIP-4844 (Blobs)](https://eips.ethereum.org/EIPS/eip-4844)
- [EIP-7685 (Execution Requests)](https://eips.ethereum.org/EIPS/eip-7685)

---

## 11. Open Questions

### Resolved

1. **Capability negotiation**: ✅ Implemented as `GET /capabilities` - returns list of supported endpoints. CL can query capabilities before making other calls. No need for bidirectional exchange in REST model.

2. **Optional field handling**: ✅ Resolved by using explicit `present: bool` wrapper pattern instead of SSZ Union types. This approach is portable, explicit, and avoids Union complexity.

### Open for Future Discussion

3. **Streaming for large responses**: Should `getPayloadBodies` support streaming for very large responses, or is chunked transfer encoding sufficient?

4. **WebSocket support**: Should we define a WebSocket variant for subscription-style use cases (akin to JSON-RPC subscriptions)?

5. **Compression**: Should Brotli/gzip compression be recommended for large SSZ payloads?

---

## 12. Final File Inventory

```
engine-rest-api/
├── README.md                          # Project overview, quick start, endpoint table
├── IMPLEMENTATION_PLAN.md             # This document (design decisions, roadmap)
├── beacon-node-oapi.yaml              # Root OpenAPI 3.1.0 specification
│
├── apis/                              # Endpoint definitions
│   ├── payloads/
│   │   ├── submit.yaml                # POST /payloads (newPayload)
│   │   ├── get.yaml                   # GET /payloads/{id} (getPayload)
│   │   └── bodies/
│   │       ├── by-hash.yaml           # POST /payloads/bodies/by-hash
│   │       └── by-range.yaml          # POST /payloads/bodies/by-range
│   ├── forkchoice/
│   │   └── update.yaml                # POST /forkchoice (forkchoiceUpdated)
│   ├── blobs/
│   │   └── get.yaml                   # POST /blobs (getBlobs)
│   └── client/
│       ├── version.yaml               # GET /client/version
│       └── capabilities.yaml          # GET /capabilities
│
├── types/                             # SSZ type definitions (OpenAPI schemas)
│   ├── primitives.yaml                # PayloadId, Hash32, ExecutionAddress, etc.
│   ├── forkchoice.yaml                # ForkchoiceState, PayloadStatus, PayloadStatusCode
│   ├── payload.yaml                   # PayloadAttributesV3, request/response types
│   ├── blobs.yaml                     # BlobsBundleV1, BlobAndProofV1, GetBlobs*
│   ├── bodies.yaml                    # ExecutionPayloadBody, GetPayloadBodies*
│   └── client.yaml                    # ClientVersion, CapabilitiesResponse
│
├── ssz/                               # Human-readable SSZ documentation
│   ├── README.md                      # Type overview, hierarchy diagram, encoding examples
│   └── types.md                       # Full Python-style type definitions
│
├── params/
│   └── index.yaml                     # Shared parameters (PayloadIdParam)
│
├── examples/                          # Usage examples and workflows
│   ├── newPayload.md                  # Submit payload example
│   ├── forkchoiceUpdated.md           # Fork choice update examples
│   ├── getPayload.md                  # Retrieve payload example
│   └── workflow.md                    # Complete block production workflow
│
├── docs/
│   └── json-rpc-mapping.md            # JSON-RPC to REST migration guide
│
└── tests/
    └── validate.sh                    # Spec validation script
```

**Total files:** 25
**Spec status:** ✅ Complete (Phases 1-3)

---

## Appendix A: JSON-RPC to REST Mapping

| JSON-RPC Method | REST Endpoint | Notes |
|-----------------|---------------|-------|
| `engine_newPayloadV4` | `POST /engine/v1/payloads` | Payload in body |
| `engine_forkchoiceUpdatedV3` | `POST /engine/v1/forkchoice` | Both state and attributes in body |
| `engine_getPayloadV4` | `GET /engine/v1/payloads/{id}` | ID in path |
| `engine_getPayloadBodiesByHashV1` | `POST /engine/v1/payloads/bodies/by-hash` | Hash list in body |
| `engine_getPayloadBodiesByRangeV1` | `POST /engine/v1/payloads/bodies/by-range` | Range params in body |
| `engine_getBlobsV1` | `POST /engine/v1/blobs` | Hash list in body |
| `engine_exchangeCapabilities` | `GET /engine/v1/capabilities` | Simple query |
| `engine_getClientVersionV1` | `GET /engine/v1/client/version` | Simple query |

## Appendix B: Comparison with Beacon APIs

| Aspect | Beacon APIs | Engine REST API |
|--------|-------------|-----------------|
| Primary encoding | JSON (SSZ optional) | SSZ only |
| Versioning | Path-based | Path-based |
| Error format | JSON with code/message | HTTP status + text |
| Auth | None (public) | JWT (private) |
| Audience | External (validators, explorers) | Internal (CL↔EL) |
