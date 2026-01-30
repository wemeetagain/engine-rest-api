# Engine REST API

A standalone REST+SSZ specification for the Ethereum Engine API, replacing JSON-RPC with resource-oriented REST and pure SSZ encoding.

[![OpenAPI](https://img.shields.io/badge/OpenAPI-3.1.0-green.svg)](beacon-node-oapi.yaml)
[![License](https://img.shields.io/badge/license-CC0--1.0-blue.svg)](https://creativecommons.org/publicdomain/zero/1.0/)

## Overview

The Engine API enables communication between Ethereum consensus layer (CL) and execution layer (EL) clients. This specification provides a modern REST+SSZ alternative to the legacy JSON-RPC interface, offering:

- **Pure SSZ encoding** - Compact binary format, no JSON parsing overhead
- **Resource-oriented REST** - Intuitive URL structure, standard HTTP semantics
- **Path-based versioning** - Clear upgrade path (like beacon-apis)
- **Strong typing** - Explicit SSZ schemas for all types

## Quick Start

### Base URL

```
http://localhost:8551/engine/v1
```

### Authentication

All endpoints require JWT authentication:

```bash
# Generate JWT token (HS256, shared secret)
JWT_SECRET="0x1234...abcd"  # 32-byte hex secret
TOKEN=$(python3 -c "import jwt, time; print(jwt.encode({'iat': int(time.time())}, bytes.fromhex('${JWT_SECRET#0x}'), algorithm='HS256'))")

# Make request
curl -X POST http://localhost:8551/engine/v1/payloads \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @payload.ssz
```

### Content Types

| Direction | Content-Type |
|-----------|--------------|
| Request body | `application/octet-stream` (SSZ) |
| Response body (success) | `application/octet-stream` (SSZ) |
| Response body (error) | `text/plain` |

## API Endpoints

| Method | Endpoint | Description | JSON-RPC Equivalent |
|--------|----------|-------------|---------------------|
| `POST` | `/payloads` | Submit execution payload for validation | `engine_newPayloadV4` |
| `GET` | `/payloads/{payload_id}` | Retrieve built payload | `engine_getPayloadV4` |
| `POST` | `/payloads/bodies/by-hash` | Get payload bodies by block hash | `engine_getPayloadBodiesByHashV1` |
| `POST` | `/payloads/bodies/by-range` | Get payload bodies by block range | `engine_getPayloadBodiesByRangeV1` |
| `POST` | `/forkchoice` | Update fork choice state | `engine_forkchoiceUpdatedV3` |
| `POST` | `/blobs` | Retrieve blobs from pool | `engine_getBlobsV1` |
| `POST` | `/client/version` | Exchange client version info | `engine_getClientVersionV1` |
| `POST` | `/capabilities` | Exchange supported endpoints | `engine_exchangeCapabilities` |

## Usage Examples

### Submit New Payload (newPayload)

```bash
# SSZ-encode your NewPayloadRequest, then:
curl -X POST http://localhost:8551/engine/v1/payloads \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/octet-stream" \
  -H "Accept: application/octet-stream" \
  --data-binary @new_payload_request.ssz \
  -o payload_status.ssz
```

### Update Fork Choice

```bash
# With payload attributes (start block building):
curl -X POST http://localhost:8551/engine/v1/forkchoice \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @forkchoice_request.ssz \
  -o forkchoice_response.ssz
```

### Retrieve Built Payload

```bash
curl -X GET http://localhost:8551/engine/v1/payloads/0x1234567890abcdef \
  -H "Authorization: Bearer $TOKEN" \
  -H "Accept: application/octet-stream" \
  -o get_payload_response.ssz
```

## SSZ Encoding

All request and response bodies use [Simple Serialize (SSZ)](https://github.com/ethereum/consensus-specs/blob/dev/ssz/simple-serialize.md) encoding.

### Key Points

1. **Fixed-size types** are encoded directly (no length prefix)
2. **Variable-size types** use 4-byte offsets
3. **Lists** are prefixed with 4-byte length (element count for fixed-size items, byte length for variable)
4. **Little-endian** byte order for all integers

### Optional Fields

SSZ lacks native optional types. This spec uses wrapper patterns:

```python
# Instead of: Optional[PayloadAttributesV3]
# We use:
class ForkchoiceUpdatedRequest(Container):
    forkchoice_state: ForkchoiceState
    payload_attributes_present: bool        # indicates if meaningful
    payload_attributes: PayloadAttributesV3 # ignored if not present
```

See [ssz/README.md](ssz/README.md) for complete type definitions.

## Error Handling

Errors return HTTP status codes with plain text bodies:

| Status | Meaning | JSON-RPC Equivalent |
|--------|---------|---------------------|
| 200 | Success | - |
| 400 | Bad Request (malformed SSZ) | -32602 |
| 401 | Unauthorized (invalid JWT) | - |
| 404 | Not Found (unknown payload) | -38001 |
| 409 | Conflict (invalid forkchoice) | -38002 |
| 422 | Unprocessable (invalid attributes) | -38003 |
| 413 | Request Too Large | -38004 |
| 501 | Unsupported Fork | -38005 |
| 500 | Internal Server Error | -32603 |

**Example error response:**
```
HTTP/1.1 404 Not Found
Content-Type: text/plain

Unknown payload: 0x1234567890abcdef
```

## Authentication

This API uses JWT authentication, identical to the existing Engine API:

1. **Shared Secret**: CL and EL share a 32-byte hex-encoded secret
2. **Token Format**: HS256 JWT with `iat` (issued-at) claim
3. **Time Tolerance**: Tokens valid within ±60 seconds of current time

### JWT Secret File

```bash
# Generate secret
openssl rand -hex 32 > jwt.hex

# Use in client configuration
--jwt-secret=jwt.hex
```

### Token Generation

```python
import jwt
import time

secret = bytes.fromhex("your-32-byte-hex-secret")
token = jwt.encode({"iat": int(time.time())}, secret, algorithm="HS256")
```

## Repository Structure

```
engine-rest-api/
├── README.md                     # This file
├── IMPLEMENTATION_PLAN.md        # Design decisions and roadmap
├── beacon-node-oapi.yaml         # Root OpenAPI 3.1.0 specification
├── apis/                         # Endpoint definitions
│   ├── payloads/
│   │   ├── submit.yaml           # POST /payloads
│   │   ├── get.yaml              # GET /payloads/{id}
│   │   └── bodies/
│   │       ├── by-hash.yaml      # POST /payloads/bodies/by-hash
│   │       └── by-range.yaml     # POST /payloads/bodies/by-range
│   ├── forkchoice/
│   │   └── update.yaml           # POST /forkchoice
│   ├── blobs/
│   │   └── get.yaml              # POST /blobs
│   └── client/
│       ├── version.yaml          # GET /client/version
│       └── capabilities.yaml     # GET /capabilities
├── types/                        # SSZ type definitions (OpenAPI)
│   ├── constants.yaml            # All protocol constants (single source of truth)
│   ├── primitives.yaml           # PayloadId, Hash32, etc.
│   ├── forkchoice.yaml           # ForkchoiceState, PayloadStatus
│   ├── payload.yaml              # PayloadAttributes, requests/responses
│   ├── blobs.yaml                # BlobsBundle, BlobAndProof
│   ├── bodies.yaml               # ExecutionPayloadBody
│   └── client.yaml               # ClientVersion, Capabilities
├── ssz/                          # Human-readable SSZ documentation
│   ├── README.md                 # Type overview and hierarchy
│   └── types.md                  # Full type definitions
├── params/
│   └── index.yaml                # Shared parameters
├── examples/                     # Usage examples
│   ├── newPayload.md
│   ├── forkchoiceUpdated.md
│   ├── getPayload.md
│   └── workflow.md               # Full block production flow
├── docs/
│   └── json-rpc-mapping.md       # Migration guide from JSON-RPC
└── tests/
    └── validate.sh               # Spec validation script
```

## Related Specifications

- **[Execution APIs](https://github.com/ethereum/execution-apis)** - Original JSON-RPC Engine API
- **[Beacon APIs](https://github.com/ethereum/beacon-apis)** - REST API for consensus layer
- **[Consensus Specs](https://github.com/ethereum/consensus-specs)** - SSZ type definitions
- **[EIP-4844](https://eips.ethereum.org/EIPS/eip-4844)** - Blob transactions (Deneb)
- **[EIP-7685](https://eips.ethereum.org/EIPS/eip-7685)** - Execution layer requests (Prague)

## Version History

| Version | Fork Target | Changes |
|---------|-------------|---------|
| v1.0.0 | Prague/Pectra | Initial release with full Engine API surface |

### Key Prague/Pectra Updates

- **MAX_BLOBS_PER_BLOCK**: Increased from 6 (Deneb) to 9 (EIP-7691)
- **Execution Requests**: EIP-7685 deposits, withdrawal requests, consolidations
- All constants consolidated in `types/constants.yaml`

## Contributing

Contributions welcome! Please:

1. Open an issue to discuss changes
2. Follow the existing style for YAML and documentation
3. Run `tests/validate.sh` before submitting

## License

This specification is released under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/).
