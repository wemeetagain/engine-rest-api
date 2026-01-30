# newPayload Example

Submit an execution payload for validation.

## Endpoint

```
POST /engine/v1/payloads
```

## Request

### Headers

```http
POST /engine/v1/payloads HTTP/1.1
Host: localhost:8551
Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
Content-Type: application/octet-stream
Accept: application/octet-stream
```

### Body (SSZ)

```python
NewPayloadRequest {
    execution_payload: ExecutionPayload {
        parent_hash: 0xabc123...
        fee_recipient: 0x1234567890abcdef1234567890abcdef12345678
        state_root: 0xdef456...
        receipts_root: 0x789abc...
        logs_bloom: [256 bytes]
        prev_randao: 0x111222...
        block_number: 19000000
        gas_limit: 30000000
        gas_used: 15000000
        timestamp: 1704067200
        extra_data: [0..32 bytes]
        base_fee_per_gas: 20000000000
        block_hash: 0xfed321...
        transactions: [tx1, tx2, tx3, ...]
        withdrawals: [withdrawal1, withdrawal2, ...]
        blob_gas_used: 131072
        excess_blob_gas: 0
    }
    expected_blob_versioned_hashes: [
        0x01abc123...,  # versioned hash for blob tx 1
        0x01def456...   # versioned hash for blob tx 2
    ]
    parent_beacon_block_root: 0x999888...
    execution_requests: [
        0x00...(deposit request),
        0x01...(withdrawal request)
    ]
}
```

## Response

### Success (200 OK)

```python
PayloadStatus {
    status: 0                    # VALID
    latest_valid_hash_present: true
    latest_valid_hash: 0xfed321...  # Same as block_hash
    validation_error: []         # Empty - no error
}
```

### Invalid Payload (200 OK, status=INVALID)

```python
PayloadStatus {
    status: 1                    # INVALID
    latest_valid_hash_present: true
    latest_valid_hash: 0xabc123...  # Parent hash (last valid)
    validation_error: b"invalid state root"
}
```

### Syncing (200 OK, status=SYNCING)

```python
PayloadStatus {
    status: 2                    # SYNCING
    latest_valid_hash_present: false
    latest_valid_hash: 0x0000...    # Ignored
    validation_error: []
}
```

## Error Responses

### Bad Request (400)

```http
HTTP/1.1 400 Bad Request
Content-Type: text/plain

Invalid SSZ encoding: expected 32 bytes for parent_hash, got 20
```

### Unauthorized (401)

```http
HTTP/1.1 401 Unauthorized
Content-Type: text/plain

Invalid JWT: token expired
```

### Unsupported Fork (501)

```http
HTTP/1.1 501 Not Implemented
Content-Type: text/plain

Unsupported fork: payload contains executionRequests but client does not support Prague
```

## Example Flow (Pseudocode)

```python
import ssz
from engine_api import NewPayloadRequest, PayloadStatus

# Build request
request = NewPayloadRequest(
    execution_payload=payload,
    expected_blob_versioned_hashes=blob_hashes,
    parent_beacon_block_root=parent_root,
    execution_requests=requests
)

# Serialize to SSZ
request_bytes = ssz.encode(request)

# Send HTTP request
response = http.post(
    "http://localhost:8551/engine/v1/payloads",
    headers={
        "Authorization": f"Bearer {jwt_token}",
        "Content-Type": "application/octet-stream"
    },
    body=request_bytes
)

# Parse response
if response.status == 200:
    status = ssz.decode(response.body, PayloadStatus)
    
    if status.status == PayloadStatusCode.VALID:
        print(f"Payload valid: {status.latest_valid_hash.hex()}")
    elif status.status == PayloadStatusCode.INVALID:
        print(f"Payload invalid: {status.validation_error.decode()}")
        print(f"Last valid: {status.latest_valid_hash.hex()}")
    elif status.status == PayloadStatusCode.SYNCING:
        print("EL is syncing, retry later")
    elif status.status == PayloadStatusCode.ACCEPTED:
        print("Payload accepted for optimistic processing")
else:
    print(f"Error {response.status}: {response.body.decode()}")
```

## Notes

1. **Blob verification**: The EL verifies that `expected_blob_versioned_hashes` matches the actual versioned hashes computed from blob transactions in the payload.

2. **Execution requests** (Prague): Contains deposit requests, withdrawal requests, and consolidation requests extracted from the EVM execution.

3. **Parent beacon block root** (EIP-4788): Used to update the beacon roots contract for smart contract access.

4. **Idempotency**: Submitting the same valid payload multiple times returns VALID each time.
