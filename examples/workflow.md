# Block Production Workflow

Complete workflow for block production from the Consensus Layer perspective.

## Overview

```
┌────────────────────────────────────────────────────────────────────────────┐
│                           SLOT TIMELINE                                     │
├────────────────────────────────────────────────────────────────────────────┤
│  t=0s              t=4s                t=8s              t=12s              │
│    │                 │                   │                  │               │
│    ▼                 ▼                   ▼                  ▼               │
│  ┌───────┐        ┌─────────┐        ┌──────────┐     ┌──────────┐         │
│  │ Start │        │ Attest  │        │ Get      │     │ Next     │         │
│  │ Build │        │ to Head │        │ Payload  │     │ Slot     │         │
│  └───────┘        └─────────┘        └──────────┘     └──────────┘         │
│                                           │                                 │
│                                           ▼                                 │
│                                    ┌──────────────┐                        │
│                                    │ Publish Block│                        │
│                                    └──────────────┘                        │
└────────────────────────────────────────────────────────────────────────────┘
```

## Sequence Diagram

```
Consensus Layer                                      Execution Layer
     │                                                     │
     │  ══════════════ NEW SLOT (PROPOSER) ══════════════  │
     │                                                     │
     │  POST /forkchoice (with payload attributes)         │
     ├────────────────────────────────────────────────────►│
     │                                                     │
     │         ForkchoiceUpdatedResponse                   │
     │         { payload_id: 0x1234... }                   │
     │◄────────────────────────────────────────────────────┤
     │                                                     │
     │        ... EL builds optimized block ...            │
     │                                                     │
     │  GET /payloads/0x1234...                           │
     ├────────────────────────────────────────────────────►│
     │                                                     │
     │         GetPayloadResponse                          │
     │         { execution_payload, blobs_bundle, ... }    │
     │◄────────────────────────────────────────────────────┤
     │                                                     │
     │  ══════════════ BUILD BEACON BLOCK ═══════════════  │
     │                                                     │
     │  POST /payloads (newPayload for own block)          │
     ├────────────────────────────────────────────────────►│
     │                                                     │
     │         PayloadStatus { status: VALID }             │
     │◄────────────────────────────────────────────────────┤
     │                                                     │
     │  POST /forkchoice (update head to new block)        │
     ├────────────────────────────────────────────────────►│
     │                                                     │
     │         ForkchoiceUpdatedResponse { status: VALID } │
     │◄────────────────────────────────────────────────────┤
     │                                                     │
```

## Detailed Steps

### Step 1: Slot Start - Initiate Block Building

**When:** Immediately at slot start (t=0)

**Purpose:** Start EL block building as early as possible

```python
def on_slot_start(slot: int):
    if am_i_proposer(slot):
        # Prepare payload attributes
        attributes = PayloadAttributesV3(
            timestamp=slot_to_timestamp(slot),
            prev_randao=get_randao_mix(slot),
            suggested_fee_recipient=get_proposer_fee_recipient(slot),
            withdrawals=get_expected_withdrawals(slot),
            parent_beacon_block_root=get_current_beacon_root()
        )
        
        # Send forkchoiceUpdated with attributes
        request = ForkchoiceUpdatedRequest(
            forkchoice_state=ForkchoiceState(
                head_block_hash=get_execution_head(),
                safe_block_hash=get_execution_safe(),
                finalized_block_hash=get_execution_finalized()
            ),
            payload_attributes_present=True,
            payload_attributes=attributes
        )
        
        response = send_forkchoice_updated(request)
        
        if response.payload_status.status == VALID:
            store_payload_id(slot, response.payload_id)
        else:
            log.warning(f"forkchoiceUpdated returned {response.payload_status.status}")
```

### Step 2: Attestation Deadline - Attest

**When:** 4 seconds into slot (t=4)

**Purpose:** Attest to current head (normal validator duty, not block production specific)

```python
def on_attestation_deadline(slot: int):
    # Regular attestation (all validators)
    attestation = create_attestation(slot)
    broadcast(attestation)
```

### Step 3: Block Production - Retrieve Payload

**When:** ~8 seconds into slot (configurable, balance build time vs propagation time)

**Purpose:** Get the built payload and construct beacon block

```python
def on_block_deadline(slot: int):
    if not am_i_proposer(slot):
        return
    
    payload_id = get_stored_payload_id(slot)
    if not payload_id:
        log.error("No payload_id for slot")
        return
    
    # Retrieve built payload
    response = get_payload(payload_id)
    
    # Decide: local vs builder
    if should_use_local_payload(response):
        # Build full beacon block
        block = build_beacon_block(
            slot=slot,
            proposer_index=get_proposer_index(slot),
            parent_root=get_beacon_parent_root(),
            state_root=compute_state_root(...),
            body=BeaconBlockBody(
                execution_payload=response.execution_payload,
                blob_kzg_commitments=response.blobs_bundle.commitments,
                execution_requests=response.execution_requests,
                # ... other fields ...
            )
        )
        
        # Build blob sidecars
        sidecars = build_blob_sidecars(
            block=block,
            blobs=response.blobs_bundle.blobs,
            proofs=response.blobs_bundle.proofs
        )
        
        # Broadcast
        broadcast_block(block)
        broadcast_blobs(sidecars)
    else:
        # Use builder (separate flow)
        submit_builder_block(slot)
```

### Step 4: Import Own Block

**When:** After broadcasting

**Purpose:** Import and validate our own block

```python
def after_broadcast(block: SignedBeaconBlock):
    # Submit payload to EL for validation
    request = NewPayloadRequest(
        execution_payload=block.body.execution_payload,
        expected_blob_versioned_hashes=compute_versioned_hashes(
            block.body.blob_kzg_commitments
        ),
        parent_beacon_block_root=block.parent_root,
        execution_requests=block.body.execution_requests
    )
    
    status = new_payload(request)
    
    if status.status != VALID:
        log.error(f"Own block failed validation: {status}")
        return
    
    # Update fork choice to include new block
    update_forkchoice = ForkchoiceUpdatedRequest(
        forkchoice_state=ForkchoiceState(
            head_block_hash=block.body.execution_payload.block_hash,
            safe_block_hash=get_execution_safe(),
            finalized_block_hash=get_execution_finalized()
        ),
        payload_attributes_present=False,
        payload_attributes=PayloadAttributesV3()
    )
    
    forkchoice_updated(update_forkchoice)
```

---

## Non-Proposer Workflow (Importing Blocks)

When receiving a block from the network:

```python
def on_block_received(block: SignedBeaconBlock):
    # 1. Validate beacon block (signatures, etc.)
    if not validate_beacon_block(block):
        return
    
    # 2. Submit execution payload to EL
    request = NewPayloadRequest(
        execution_payload=block.body.execution_payload,
        expected_blob_versioned_hashes=compute_versioned_hashes(
            block.body.blob_kzg_commitments
        ),
        parent_beacon_block_root=block.parent_root,
        execution_requests=block.body.execution_requests
    )
    
    status = new_payload(request)
    
    if status.status == INVALID:
        log.warning(f"Block {block.slot} has invalid payload")
        reject_block(block)
        return
    
    if status.status == SYNCING:
        # Queue for later, EL is catching up
        queue_for_retry(block)
        return
    
    # 3. Update fork choice if this becomes head
    if should_be_head(block):
        forkchoice_updated(ForkchoiceUpdatedRequest(
            forkchoice_state=ForkchoiceState(
                head_block_hash=block.body.execution_payload.block_hash,
                safe_block_hash=compute_safe_block(),
                finalized_block_hash=compute_finalized_block()
            ),
            payload_attributes_present=False,
            payload_attributes=PayloadAttributesV3()
        ))
```

---

## Error Handling

### forkchoiceUpdated Returns SYNCING

```python
if fcu_response.payload_status.status == SYNCING:
    # EL is not ready - fallback options:
    # 1. Skip proposing this slot
    # 2. Use builder exclusively
    # 3. Wait and retry (risky - might miss slot)
    log.warning("EL syncing, cannot build local block")
```

### getPayload Returns 404

```python
try:
    payload = get_payload(payload_id)
except PayloadNotFoundError:
    # Payload expired or was never created
    # This shouldn't happen if forkchoiceUpdated succeeded
    log.error("Payload not found - possible timing issue")
    # Fallback: use builder or skip
```

### newPayload Returns INVALID for Network Block

```python
if status.status == INVALID:
    # This block is invalid - do not follow this chain
    # Mark block as invalid and don't attest to it
    mark_execution_invalid(block)
    
    # Report latest valid hash for fork choice
    if status.latest_valid_hash_present:
        set_optimistic_root(status.latest_valid_hash)
```

---

## API Calls Summary (Per Slot)

| Scenario | API Calls |
|----------|-----------|
| **Proposer (local build)** | forkchoiceUpdated (w/ attrs) → getPayload → newPayload → forkchoiceUpdated |
| **Proposer (builder)** | forkchoiceUpdated (w/ attrs) → [builder flow] → newPayload → forkchoiceUpdated |
| **Non-proposer** | newPayload → forkchoiceUpdated |

---

## Timing Recommendations

| Event | Time in Slot | Notes |
|-------|--------------|-------|
| Start build | t=0s | As early as possible |
| Attestation | t=4s | Standard attestation deadline |
| Get payload | t=8s-10s | Balance build time vs propagation |
| Block deadline | t=12s | Must be before next slot |

**Note:** These timings are configurable. The key trade-off is:
- **Earlier getPayload**: More time for propagation, but less optimized block
- **Later getPayload**: More optimized block, but risk of late/missed slot
