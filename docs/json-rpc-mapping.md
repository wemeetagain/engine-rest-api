# JSON-RPC to REST API Mapping

This document provides a comprehensive mapping from the legacy JSON-RPC Engine API to the new REST+SSZ API, serving as a migration guide for implementers.

## Quick Reference

| JSON-RPC Method | REST Endpoint | HTTP Method |
|-----------------|---------------|-------------|
| `engine_newPayloadV4` | `/engine/v1/payloads` | POST |
| `engine_forkchoiceUpdatedV3` | `/engine/v1/forkchoice` | POST |
| `engine_getPayloadV4` | `/engine/v1/payloads/{payload_id}` | GET |
| `engine_getPayloadBodiesByHashV1` | `/engine/v1/payloads/bodies/by-hash` | POST |
| `engine_getPayloadBodiesByRangeV1` | `/engine/v1/payloads/bodies/by-range` | POST |
| `engine_getBlobsV1` | `/engine/v1/blobs` | POST |
| `engine_getClientVersionV1` | `/engine/v1/client/version` | GET |
| `engine_exchangeCapabilities` | `/engine/v1/capabilities` | GET |

---

## Detailed Method Mappings

### engine_newPayloadV4

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_newPayloadV4",
  "params": [
    { /* ExecutionPayload */ },
    ["0xabc123...", "0xdef456..."],  // expectedBlobVersionedHashes
    "0x999888...",                    // parentBeaconBlockRoot
    ["0x00...", "0x01..."]            // executionRequests
  ],
  "id": 1
}
```

**REST:**
```http
POST /engine/v1/payloads
Content-Type: application/octet-stream

<SSZ-encoded NewPayloadRequest>
```

**Parameter Mapping:**

| JSON-RPC Param | SSZ Field |
|----------------|-----------|
| `params[0]` | `NewPayloadRequest.execution_payload` |
| `params[1]` | `NewPayloadRequest.expected_blob_versioned_hashes` |
| `params[2]` | `NewPayloadRequest.parent_beacon_block_root` |
| `params[3]` | `NewPayloadRequest.execution_requests` |

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result.status` | `PayloadStatus.status` (enum: VALID=0, INVALID=1, SYNCING=2, ACCEPTED=3) |
| `result.latestValidHash` | `PayloadStatus.latest_valid_hash` (with `latest_valid_hash_present`) |
| `result.validationError` | `PayloadStatus.validation_error` |

---

### engine_forkchoiceUpdatedV3

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_forkchoiceUpdatedV3",
  "params": [
    {
      "headBlockHash": "0xabc123...",
      "safeBlockHash": "0xdef456...",
      "finalizedBlockHash": "0x789abc..."
    },
    {  // Optional - can be null
      "timestamp": "0x1234",
      "prevRandao": "0x111222...",
      "suggestedFeeRecipient": "0xfee0...",
      "withdrawals": [...],
      "parentBeaconBlockRoot": "0xbeac..."
    }
  ],
  "id": 1
}
```

**REST:**
```http
POST /engine/v1/forkchoice
Content-Type: application/octet-stream

<SSZ-encoded ForkchoiceUpdatedRequest>
```

**Parameter Mapping:**

| JSON-RPC Param | SSZ Field |
|----------------|-----------|
| `params[0].headBlockHash` | `ForkchoiceUpdatedRequest.forkchoice_state.head_block_hash` |
| `params[0].safeBlockHash` | `ForkchoiceUpdatedRequest.forkchoice_state.safe_block_hash` |
| `params[0].finalizedBlockHash` | `ForkchoiceUpdatedRequest.forkchoice_state.finalized_block_hash` |
| `params[1]` (presence) | `ForkchoiceUpdatedRequest.payload_attributes_present` |
| `params[1].timestamp` | `ForkchoiceUpdatedRequest.payload_attributes.timestamp` |
| `params[1].prevRandao` | `ForkchoiceUpdatedRequest.payload_attributes.prev_randao` |
| `params[1].suggestedFeeRecipient` | `ForkchoiceUpdatedRequest.payload_attributes.suggested_fee_recipient` |
| `params[1].withdrawals` | `ForkchoiceUpdatedRequest.payload_attributes.withdrawals` |
| `params[1].parentBeaconBlockRoot` | `ForkchoiceUpdatedRequest.payload_attributes.parent_beacon_block_root` |

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result.payloadStatus.*` | `ForkchoiceUpdatedResponse.payload_status.*` |
| `result.payloadId` (presence) | `ForkchoiceUpdatedResponse.payload_id_present` |
| `result.payloadId` | `ForkchoiceUpdatedResponse.payload_id` |

---

### engine_getPayloadV4

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_getPayloadV4",
  "params": ["0x1234567890abcdef"],
  "id": 1
}
```

**REST:**
```http
GET /engine/v1/payloads/0x1234567890abcdef
Accept: application/octet-stream
```

**Parameter Mapping:**

| JSON-RPC Param | REST |
|----------------|------|
| `params[0]` | Path parameter `{payload_id}` |

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result.executionPayload` | `GetPayloadResponse.execution_payload` |
| `result.blockValue` | `GetPayloadResponse.block_value` |
| `result.blobsBundle.commitments` | `GetPayloadResponse.blobs_bundle.commitments` |
| `result.blobsBundle.proofs` | `GetPayloadResponse.blobs_bundle.proofs` |
| `result.blobsBundle.blobs` | `GetPayloadResponse.blobs_bundle.blobs` |
| `result.shouldOverrideBuilder` | `GetPayloadResponse.should_override_builder` |
| `result.executionRequests` | `GetPayloadResponse.execution_requests` |

---

### engine_getPayloadBodiesByHashV1

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_getPayloadBodiesByHashV1",
  "params": [
    ["0xabc123...", "0xdef456...", "0x789abc..."]
  ],
  "id": 1
}
```

**REST:**
```http
POST /engine/v1/payloads/bodies/by-hash
Content-Type: application/octet-stream

<SSZ-encoded GetPayloadBodiesByHashRequest>
```

**Parameter Mapping:**

| JSON-RPC Param | SSZ Field |
|----------------|-----------|
| `params[0]` | `GetPayloadBodiesByHashRequest.block_hashes` |

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result[i]` (presence) | `GetPayloadBodiesResponse.bodies[i].present` |
| `result[i].transactions` | `GetPayloadBodiesResponse.bodies[i].body.transactions` |
| `result[i].withdrawals` (presence) | `GetPayloadBodiesResponse.bodies[i].body.withdrawals_present` |
| `result[i].withdrawals` | `GetPayloadBodiesResponse.bodies[i].body.withdrawals` |

---

### engine_getPayloadBodiesByRangeV1

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_getPayloadBodiesByRangeV1",
  "params": ["0x100", "0x10"],  // start, count as hex
  "id": 1
}
```

**REST:**
```http
POST /engine/v1/payloads/bodies/by-range
Content-Type: application/octet-stream

<SSZ-encoded GetPayloadBodiesByRangeRequest>
```

**Parameter Mapping:**

| JSON-RPC Param | SSZ Field |
|----------------|-----------|
| `params[0]` | `GetPayloadBodiesByRangeRequest.start` |
| `params[1]` | `GetPayloadBodiesByRangeRequest.count` |

---

### engine_getBlobsV1

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_getBlobsV1",
  "params": [
    ["0x01abc123...", "0x01def456..."]
  ],
  "id": 1
}
```

**REST:**
```http
POST /engine/v1/blobs
Content-Type: application/octet-stream

<SSZ-encoded GetBlobsRequest>
```

**Parameter Mapping:**

| JSON-RPC Param | SSZ Field |
|----------------|-----------|
| `params[0]` | `GetBlobsRequest.versioned_hashes` |

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result[i]` (presence) | `GetBlobsResponse.blobs[i].present` |
| `result[i].blob` | `GetBlobsResponse.blobs[i].blob_and_proof.blob` |
| `result[i].proof` | `GetBlobsResponse.blobs[i].blob_and_proof.proof` |

---

### engine_getClientVersionV1

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_getClientVersionV1",
  "params": [
    {
      "code": "CL",
      "name": "Lodestar",
      "version": "v1.15.0",
      "commit": "0xabcd1234"
    }
  ],
  "id": 1
}
```

**REST:**
```http
GET /engine/v1/client/version
Accept: application/octet-stream
```

⚠️ **Migration Note: Semantic Change**

The JSON-RPC version includes the CL client version in the request, enabling
bidirectional version exchange. The EL can log this information for debugging,
telemetry, and compatibility tracking.

**The REST endpoint intentionally drops this parameter:**
- REST version is a simple GET with no request body
- CL client version is NOT transmitted to the EL

**Rationale:** The primary use case is for the CL to identify the EL, not vice
versa. CL→EL version info was rarely utilized in practice. If needed, alternative
approaches include external configuration or telemetry systems.

**Impact:** EL implementations that logged or used CL client info will no longer
receive it via this endpoint.

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result[i].code` | `ClientVersionResponse.versions[i].code` |
| `result[i].name` | `ClientVersionResponse.versions[i].name` |
| `result[i].version` | `ClientVersionResponse.versions[i].version` |
| `result[i].commit` | `ClientVersionResponse.versions[i].commit` |

---

### engine_exchangeCapabilities

**JSON-RPC:**
```json
{
  "jsonrpc": "2.0",
  "method": "engine_exchangeCapabilities",
  "params": [
    ["engine_newPayloadV4", "engine_forkchoiceUpdatedV3", ...]
  ],
  "id": 1
}
```

**REST:**
```http
GET /engine/v1/capabilities
Accept: application/octet-stream
```

⚠️ **Migration Note: Semantic Change**

The JSON-RPC `engine_exchangeCapabilities` is **bidirectional**:
- CL sends its supported methods in the `params` array
- EL responds with its supported methods
- Both sides learn what the other supports

**The REST endpoint is intentionally uni-directional:**
- Simple GET with no request body
- Only returns EL capabilities
- CL capabilities are NOT transmitted to the EL

**Rationale:** In practice, the EL rarely needs to know CL capabilities. The CL
drives the protocol and can discover functionality by trying endpoints and
handling errors gracefully. Removing bidirectional exchange simplifies the API.

**Impact:** EL implementations cannot determine CL capabilities via this endpoint.
If bidirectional exchange is needed, consider out-of-band negotiation or a future
`POST /capabilities` endpoint.

**Response Mapping:**

| JSON-RPC Field | SSZ Field |
|----------------|-----------|
| `result[i]` | `CapabilitiesResponse.supported_endpoints[i]` |

---

## Error Code Mapping

| JSON-RPC Error | HTTP Status | Description |
|----------------|-------------|-------------|
| `-32700` (Parse error) | 400 | Malformed SSZ |
| `-32602` (Invalid params) | 400 | Invalid parameters |
| `-32603` (Internal error) | 500 | Server error |
| `-38001` (Unknown payload) | 404 | Payload not found |
| `-38002` (Invalid forkchoice state) | 409 | Conflict |
| `-38003` (Invalid payload attributes) | 422 | Unprocessable |
| `-38004` (Request too large) | 413 | Payload too large |
| `-38005` (Unsupported fork) | 501 | Not implemented |

---

## Key Differences

### ⚠️ Semantic Changes from JSON-RPC

These changes affect behavior, not just encoding:

| Endpoint | JSON-RPC | REST | Impact |
|----------|----------|------|--------|
| `getClientVersion` | CL sends its version to EL | No CL version sent | EL cannot log/use CL client info |
| `capabilities` | Bidirectional exchange | EL capabilities only | EL cannot discover CL capabilities |
| `PayloadStatus` | Includes `INVALID_BLOCK_HASH` | Maps to `INVALID` | Same behavior, different enum |

### MAX_BLOBS_PER_BLOCK Update

The REST API targets Prague/Pectra, which increased `MAX_BLOBS_PER_BLOCK`:
- **Deneb:** 6 blobs per block
- **Prague/Pectra (EIP-7691):** 9 blobs per block (target remains 6)

Update any hardcoded limits when migrating from Deneb-era implementations.

### 1. Encoding

| Aspect | JSON-RPC | REST |
|--------|----------|------|
| Request format | JSON | SSZ binary |
| Response format | JSON | SSZ binary |
| Numbers | Hex strings | Native integers |
| Byte arrays | Hex strings | Raw bytes |
| Content-Type | `application/json` | `application/octet-stream` |

### 2. Optional Fields

| JSON-RPC | REST (SSZ) |
|----------|------------|
| `null` | `present: false` + zero values |
| Field omitted | `present: false` + zero values |
| Field present | `present: true` + actual values |

### 3. Error Responses

| JSON-RPC | REST |
|----------|------|
| Always 200 OK | Appropriate HTTP status |
| Error in `error` field | Error in response body |
| JSON error object | Plain text message |

---

## Migration Guide

### For Consensus Layer Implementers

1. **Replace HTTP client**
   - Update to send `Content-Type: application/octet-stream`
   - Handle SSZ encoding/decoding

2. **Update request builders**
   ```python
   # Before (JSON-RPC)
   request = {
       "jsonrpc": "2.0",
       "method": "engine_newPayloadV4",
       "params": [payload, hashes, root, requests],
       "id": 1
   }
   body = json.dumps(request)
   
   # After (REST)
   request = NewPayloadRequest(
       execution_payload=payload,
       expected_blob_versioned_hashes=hashes,
       parent_beacon_block_root=root,
       execution_requests=requests
   )
   body = ssz.encode(request)
   ```

3. **Update response handlers**
   ```python
   # Before (JSON-RPC)
   response = json.loads(body)
   if "error" in response:
       handle_error(response["error"])
   status = response["result"]["status"]
   
   # After (REST)
   if http_status != 200:
       handle_error(http_status, body.decode())
   status = ssz.decode(body, PayloadStatus)
   ```

4. **Handle optional fields**
   ```python
   # Before (JSON-RPC)
   latest_valid = response.get("result", {}).get("latestValidHash")
   
   # After (REST)
   if status.latest_valid_hash_present:
       latest_valid = status.latest_valid_hash
   else:
       latest_valid = None
   ```

### For Execution Layer Implementers

1. **Add REST endpoint handlers**
   - Register routes for each endpoint
   - Parse SSZ request bodies
   - Return SSZ response bodies

2. **Map existing logic**
   - Reuse existing validation and processing logic
   - Only change serialization layer

3. **Update error responses**
   ```python
   # Before (JSON-RPC)
   return {"jsonrpc": "2.0", "error": {"code": -38001, "message": "Unknown payload"}, "id": 1}
   
   # After (REST)
   return Response(status=404, body=b"Unknown payload: 0x1234...")
   ```

---

## Compatibility Notes

1. **Parallel operation**: Implementations may support both JSON-RPC and REST simultaneously during transition.

2. **Feature parity**: All JSON-RPC functionality is available via REST - no features are lost.

3. **Performance**: SSZ encoding is more compact and faster to parse than JSON, especially for large payloads with blobs.

4. **JWT authentication**: Both APIs use identical JWT authentication mechanisms.
