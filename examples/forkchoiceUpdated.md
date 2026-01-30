# forkchoiceUpdated Example

Update fork choice state and optionally initiate block building.

## Endpoint

```
POST /engine/v1/forkchoice
```

## Request (Fork Choice Only)

Update fork choice without starting block building.

### Headers

```http
POST /engine/v1/forkchoice HTTP/1.1
Host: localhost:8551
Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
Content-Type: application/octet-stream
Accept: application/octet-stream
```

### Body (SSZ)

```python
ForkchoiceUpdatedRequest {
    forkchoice_state: ForkchoiceState {
        head_block_hash: 0xabc123...
        safe_block_hash: 0xdef456...
        finalized_block_hash: 0x789abc...
    }
    payload_attributes_present: false
    payload_attributes: PayloadAttributesV3 {
        # All zeros - ignored since present=false
        timestamp: 0
        prev_randao: 0x0000...
        suggested_fee_recipient: 0x0000...
        withdrawals: []
        parent_beacon_block_root: 0x0000...
    }
}
```

### Response (200 OK)

```python
ForkchoiceUpdatedResponse {
    payload_status: PayloadStatus {
        status: 0                    # VALID
        latest_valid_hash_present: true
        latest_valid_hash: 0xabc123...  # Same as head
        validation_error: []
    }
    payload_id_present: false
    payload_id: 0x0000000000000000  # Ignored
}
```

---

## Request (With Payload Attributes)

Update fork choice AND start building a new block.

### Body (SSZ)

```python
ForkchoiceUpdatedRequest {
    forkchoice_state: ForkchoiceState {
        head_block_hash: 0xabc123...
        safe_block_hash: 0xdef456...
        finalized_block_hash: 0x789abc...
    }
    payload_attributes_present: true
    payload_attributes: PayloadAttributesV3 {
        timestamp: 1704067212           # Parent + 12 seconds
        prev_randao: 0x111222...        # RANDAO from beacon
        suggested_fee_recipient: 0xfee0...  # Block proposer address
        withdrawals: [
            Withdrawal {
                index: 100
                validator_index: 50000
                address: 0xabc...
                amount: 32000000000     # 32 ETH in Gwei
            }
        ]
        parent_beacon_block_root: 0xbeac...  # Current beacon block root
    }
}
```

### Response (200 OK)

```python
ForkchoiceUpdatedResponse {
    payload_status: PayloadStatus {
        status: 0                    # VALID
        latest_valid_hash_present: true
        latest_valid_hash: 0xabc123...
        validation_error: []
    }
    payload_id_present: true
    payload_id: 0x1234567890abcdef  # Use with GET /payloads/{id}
}
```

---

## Error Scenarios

### Invalid Forkchoice State (409 Conflict)

When the forkchoice update references unknown or inconsistent blocks:

```http
HTTP/1.1 409 Conflict
Content-Type: text/plain

Invalid forkchoice state: head 0xabc123... is not descendant of finalized 0x789abc...
```

### Invalid Payload Attributes (422 Unprocessable)

When payload attributes are invalid:

```http
HTTP/1.1 422 Unprocessable Entity
Content-Type: text/plain

Invalid payload attributes: timestamp 1704067200 is not greater than parent timestamp 1704067212
```

### Syncing Response (200 OK, status=SYNCING)

```python
ForkchoiceUpdatedResponse {
    payload_status: PayloadStatus {
        status: 2                    # SYNCING
        latest_valid_hash_present: false
        latest_valid_hash: 0x0000...
        validation_error: []
    }
    payload_id_present: false
    payload_id: 0x0000000000000000
}
```

---

## Example Flow (Pseudocode)

### Without Payload Attributes

```python
# Just updating fork choice (e.g., after importing a block)
request = ForkchoiceUpdatedRequest(
    forkchoice_state=ForkchoiceState(
        head_block_hash=new_head,
        safe_block_hash=safe_block,
        finalized_block_hash=finalized_block
    ),
    payload_attributes_present=False,
    payload_attributes=PayloadAttributesV3()  # Zero values
)

response = send_forkchoice_updated(request)

if response.payload_status.status == PayloadStatusCode.VALID:
    print("Fork choice updated successfully")
elif response.payload_status.status == PayloadStatusCode.SYNCING:
    print("EL is syncing, fork choice queued")
```

### With Payload Attributes (Block Production)

```python
# Start building a block (when we're the proposer)
request = ForkchoiceUpdatedRequest(
    forkchoice_state=ForkchoiceState(
        head_block_hash=parent_hash,
        safe_block_hash=safe_block,
        finalized_block_hash=finalized_block
    ),
    payload_attributes_present=True,
    payload_attributes=PayloadAttributesV3(
        timestamp=slot_to_timestamp(next_slot),
        prev_randao=get_randao_mix(next_slot),
        suggested_fee_recipient=proposer_fee_recipient,
        withdrawals=get_expected_withdrawals(),
        parent_beacon_block_root=current_beacon_root
    )
)

response = send_forkchoice_updated(request)

if response.payload_status.status == PayloadStatusCode.VALID:
    if response.payload_id_present:
        payload_id = response.payload_id
        print(f"Block building started, payload_id: {payload_id.hex()}")
        # Later: GET /payloads/{payload_id} to retrieve built block
    else:
        print("Fork choice valid but no payload building initiated")
```

---

## Notes

1. **Timing**: Call forkchoiceUpdated with attributes as early as possible (at slot start) to maximize block building time.

2. **Multiple calls**: If called multiple times with the same head but different attributes, EL starts a new payload build. Old payload IDs remain valid but the new one will have more time for optimization.

3. **Withdrawal ordering**: Withdrawals must be in the exact order expected by the CL. The EL does not reorder them.

4. **Zero hashes**: Using zero hash (`0x0000...`) for `safe_block_hash` or `finalized_block_hash` indicates "not yet available" during initial sync.

5. **Head validation**: EL validates that head_block_hash is known and that safe/finalized are ancestors of head.
