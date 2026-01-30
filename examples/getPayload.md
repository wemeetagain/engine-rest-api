# getPayload Example

Retrieve a built execution payload for block production.

## Endpoint

```
GET /engine/v1/payloads/{payload_id}
```

## Request

### Headers

```http
GET /engine/v1/payloads/0x1234567890abcdef HTTP/1.1
Host: localhost:8551
Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
Accept: application/octet-stream
```

### Path Parameters

| Parameter | Type | Description |
|-----------|------|-------------|
| `payload_id` | Bytes8 | Payload identifier from forkchoiceUpdated |

## Response

### Success (200 OK)

```python
GetPayloadResponse {
    execution_payload: ExecutionPayload {
        parent_hash: 0xabc123...
        fee_recipient: 0xfee0...              # May differ from suggested
        state_root: 0xdef456...
        receipts_root: 0x789abc...
        logs_bloom: [256 bytes]
        prev_randao: 0x111222...
        block_number: 19000001
        gas_limit: 30000000
        gas_used: 18500000                    # Actual gas used
        timestamp: 1704067212
        extra_data: b"geth/v1.14.0"
        base_fee_per_gas: 21000000000
        block_hash: 0xfed321...               # Hash of this payload
        transactions: [tx1, tx2, tx3, ...]    # Optimized transaction set
        withdrawals: [w1, w2, w3, ...]        # As provided in attributes
        blob_gas_used: 262144                 # 2 blobs worth
        excess_blob_gas: 0
    }
    block_value: 1500000000000000000          # 1.5 ETH in wei
    blobs_bundle: BlobsBundleV1 {
        commitments: [
            0xabc123...48bytes,
            0xdef456...48bytes
        ]
        proofs: [
            0x111222...48bytes,
            0x333444...48bytes
        ]
        blobs: [
            [131072 bytes],
            [131072 bytes]
        ]
    }
    should_override_builder: false
    execution_requests: [
        0x00...(deposit request),
        0x01...(withdrawal request),
        0x02...(consolidation request)
    ]
}
```

### Not Found (404)

```http
HTTP/1.1 404 Not Found
Content-Type: text/plain

Unknown payload: 0x1234567890abcdef
```

This occurs when:
- The payload_id was never issued
- The payload has expired (EL garbage collected it)
- The payload build was cancelled due to a reorg

## Example Flow (Pseudocode)

```python
import ssz
from engine_api import GetPayloadResponse

def retrieve_payload(payload_id: bytes) -> GetPayloadResponse:
    """Retrieve a built payload from the EL."""
    
    # Send HTTP request
    response = http.get(
        f"http://localhost:8551/engine/v1/payloads/{payload_id.hex()}",
        headers={
            "Authorization": f"Bearer {jwt_token}",
            "Accept": "application/octet-stream"
        }
    )
    
    if response.status == 200:
        return ssz.decode(response.body, GetPayloadResponse)
    elif response.status == 404:
        raise PayloadNotFoundError(response.body.decode())
    else:
        raise EngineAPIError(response.status, response.body.decode())


# Usage in block production
def produce_block(slot: int, parent_root: bytes) -> BeaconBlock:
    # 1. Start payload building (at slot start)
    fcu_response = forkchoice_updated_with_attributes(slot)
    payload_id = fcu_response.payload_id
    
    # 2. Wait for optimal time (e.g., 4 seconds into slot)
    time.sleep(4)
    
    # 3. Retrieve built payload
    get_payload_response = retrieve_payload(payload_id)
    
    # 4. Compare with builder bid
    local_value = get_payload_response.block_value
    builder_bid = get_builder_header()
    
    use_local = (
        get_payload_response.should_override_builder or
        local_value >= builder_bid.value or
        builder_bid is None
    )
    
    if use_local:
        # 5. Build beacon block with local payload
        return build_beacon_block(
            slot=slot,
            parent_root=parent_root,
            execution_payload=get_payload_response.execution_payload,
            blob_kzg_commitments=get_payload_response.blobs_bundle.commitments,
            execution_requests=get_payload_response.execution_requests
        )
    else:
        # Use builder's blinded payload
        return build_blinded_beacon_block(builder_bid)
```

## Response Fields

| Field | Description |
|-------|-------------|
| `execution_payload` | Complete execution payload for the beacon block |
| `block_value` | Total MEV + priority fees in wei |
| `blobs_bundle` | KZG data for blob sidecars |
| `should_override_builder` | True if EL recommends using this over builder |
| `execution_requests` | EIP-7685 requests (deposits, withdrawals, consolidations) |

## Notes

1. **Timing**: Call getPayload as late as practical to allow maximum optimization time. Most implementations give 3-4 seconds for building.

2. **Multiple calls**: You can call getPayload multiple times with the same payload_id. Each call returns the latest version of the payload.

3. **Block value**: The `block_value` represents the total value that would be paid to `fee_recipient`. Use this to compare against external builder bids.

4. **should_override_builder**: When true, the EL is signaling that this payload contains something important (e.g., censorship-resistant transactions) and should be preferred over a builder bid regardless of value.

5. **Blob commitment order**: The order of commitments/proofs/blobs matches the order of blob transactions in the payload. CL must preserve this order in the beacon block.

6. **Execution requests order**: The execution requests MUST be included in the beacon block in the exact order returned, with correct type prefixes.

7. **Payload expiry**: Payloads may be garbage collected after the slot passes. Always retrieve before the slot ends.
