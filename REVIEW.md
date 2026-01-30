# Engine REST API Specification - Review Report

**Reviewer:** Independent Spec Review  
**Date:** 2025-01-30  
**Spec Version:** v1.0.0 (Prague target)  
**Status:** Draft Review

---

## 1. Executive Summary

### Overall Assessment: 🟢 **Production-Ready with Minor Issues**

The Engine REST API specification is well-designed, comprehensive, and follows established best practices from the beacon-apis. The specification successfully translates all 8 JSON-RPC Engine API methods into a clean REST+SSZ interface with proper type definitions, error handling, and documentation.

**Key Strengths:**
- Excellent REST resource design following noun-based URL patterns
- Clean solution for SSZ optional fields using `present: bool` wrapper pattern
- Comprehensive type documentation with size calculations
- Good error code mapping from JSON-RPC to HTTP status codes
- Thorough migration guide for implementers

**Areas for Improvement:**
- Minor semantic changes from JSON-RPC that should be more explicitly documented
- A few type definition details need verification against source specs
- Some SSZ constants need updating for current mainnet (MAX_BLOBS_PER_BLOCK)

**Verdict:** Ready for implementation with the issues noted below addressed. No critical blockers found.

---

## 2. Findings Summary

### 🔴 Critical (0)
*None found*

### 🟠 Major (3)

| ID | Finding | Location |
|----|---------|----------|
| M1 | `engine_getClientVersionV1` semantic change not documented | `apis/client/version.yaml` |
| M2 | `exchangeCapabilities` uni-directional change | `apis/client/capabilities.yaml` |
| M3 | MAX_BLOBS_PER_BLOCK outdated for Pectra | `types/primitives.yaml` |

### 🟡 Minor (5)

| ID | Finding | Location |
|----|---------|----------|
| N1 | Missing INVALID_BLOCK_HASH status documentation | `types/forkchoice.yaml` |
| N2 | ExecutionPayloadBody missing execution_requests for Prague | `types/bodies.yaml` |
| N3 | Withdrawal type `amount` unit ambiguity | `types/payload.yaml` |
| N4 | Missing validation rule documentation | `apis/payloads/submit.yaml` |
| N5 | SSZ list max sizes differ from JSON-RPC | Multiple files |

### ⚪ Nits (4)

| ID | Finding | Location |
|----|---------|----------|
| P1 | Inconsistent field naming (snake_case vs camelCase in docs) | Various |
| P2 | Missing example values in some schema definitions | `types/client.yaml` |
| P3 | Constants file should be separate from primitives | `types/primitives.yaml` |
| P4 | Missing timeout recommendations | `apis/*.yaml` |

---

## 3. Detailed Analysis

### 3.1 Correctness

#### ✅ Method Mapping (8/8 Complete)

All eight JSON-RPC methods are properly mapped:

| JSON-RPC | REST | Status |
|----------|------|--------|
| `engine_newPayloadV4` | `POST /payloads` | ✅ Correct |
| `engine_forkchoiceUpdatedV3` | `POST /forkchoice` | ✅ Correct |
| `engine_getPayloadV4` | `GET /payloads/{id}` | ✅ Correct |
| `engine_getPayloadBodiesByHashV1` | `POST /payloads/bodies/by-hash` | ✅ Correct |
| `engine_getPayloadBodiesByRangeV1` | `POST /payloads/bodies/by-range` | ✅ Correct |
| `engine_getBlobsV1` | `POST /blobs` | ✅ Correct |
| `engine_getClientVersionV1` | `GET /client/version` | ⚠️ Semantic change |
| `engine_exchangeCapabilities` | `GET /capabilities` | ⚠️ Semantic change |

#### 🟠 M1: `engine_getClientVersionV1` Semantic Change

**Issue:** The JSON-RPC `engine_getClientVersionV1` takes the CL client's version info as an input parameter:

```json
// JSON-RPC request includes CL client info
{
  "method": "engine_getClientVersionV1",
  "params": [{
    "code": "LH",
    "name": "Lighthouse", 
    "version": "v5.0.0",
    "commit": "0xabcd1234"
  }]
}
```

The REST spec makes this a parameter-less GET, dropping the CL→EL client version exchange.

**Impact:** EL clients that log/use CL client info (for debugging, telemetry) lose this information.

**Recommendation:** Either:
1. Document this as an intentional simplification, OR
2. Add optional query parameter or request header for CL client info

#### 🟠 M2: `exchangeCapabilities` Becomes Uni-directional

**Issue:** JSON-RPC `engine_exchangeCapabilities` is bidirectional—CL sends its capabilities in the request, EL responds with its capabilities. The REST version is uni-directional (GET returns EL capabilities only).

**From source spec (common.md):**
> Request and response lists **MUST** contain Engine API methods that are currently supported by consensus and execution client software respectively.

**Impact:** EL cannot learn what capabilities CL supports. May affect future capability negotiation patterns.

**Recommendation:** Document this as an intentional design choice with rationale, or consider:
- `POST /capabilities` with CL capabilities in body, returns EL capabilities
- Query param: `GET /capabilities?cl_supported=endpoint1,endpoint2`

#### 🟠 M3: MAX_BLOBS_PER_BLOCK Outdated

**Issue:** The spec defines `MAX_BLOBS_PER_BLOCK = 6` (Deneb value).

As of Pectra/Electra, `MAX_BLOBS_PER_BLOCK` has been increased to 9 (target) with max of 12 in some proposals.

**Location:** `types/primitives.yaml`, `types/blobs.yaml`

**Recommendation:** Update to current mainnet Prague value, or make the constant fork-aware with a note about which fork it applies to.

#### ✅ Type Definitions Generally Correct

Cross-referencing against execution-apis:

| Type | Source Spec | REST Spec | Match |
|------|-------------|-----------|-------|
| `ForkchoiceStateV1` | paris.md | `ForkchoiceState` | ✅ |
| `PayloadStatusV1` | paris.md | `PayloadStatus` | ⚠️ See N1 |
| `PayloadAttributesV3` | cancun.md | `PayloadAttributesV3` | ✅ |
| `ExecutionPayloadV3` | cancun.md | Referenced | ✅ |
| `BlobsBundleV1` | cancun.md | `BlobsBundleV1` | ✅ |
| `BlobAndProofV1` | cancun.md | `BlobAndProofV1` | ✅ |
| `ExecutionPayloadBodyV1` | shanghai.md | `ExecutionPayloadBody` | ⚠️ See N2 |
| `WithdrawalV1` | shanghai.md | `Withdrawal` | ⚠️ See N3 |

#### 🟡 N1: Missing INVALID_BLOCK_HASH Status

**Issue:** The JSON-RPC `PayloadStatusV1` includes `INVALID_BLOCK_HASH` as a valid status (Paris):

```
status: enum - "VALID" | "INVALID" | "SYNCING" | "ACCEPTED" | "INVALID_BLOCK_HASH"
```

The REST spec's `PayloadStatusCode` only has 4 values (0-3), omitting `INVALID_BLOCK_HASH`.

**Note:** Shanghai spec says `INVALID_BLOCK_HASH` is "supplanted by `INVALID`", but some older ELs might still return it.

**Recommendation:** Either:
1. Add `INVALID_BLOCK_HASH = 4` for compatibility, OR
2. Document that clients must map `INVALID_BLOCK_HASH` → `INVALID` when using REST

#### 🟡 N2: ExecutionPayloadBody for Prague

**Issue:** The `ExecutionPayloadBody` type includes `transactions` and `withdrawals` but not execution requests.

For Prague payloads (with EIP-7685), the body should potentially include the execution requests hash or related data for full reconstruction.

**Source spec (shanghai.md):**
```
ExecutionPayloadBodyV1:
  - transactions: Array of DATA
  - withdrawals: Array of WithdrawalV1 | null
```

The REST spec matches this, which is correct for V1. However, a note about Prague compatibility would be helpful.

**Recommendation:** Add documentation noting that `ExecutionPayloadBodyV1` is pre-Prague, and that execution requests are part of the `execution_requests` field in `GetPayloadResponse`, not in the body retrieval endpoints.

#### 🟡 N3: Withdrawal Amount Unit Ambiguity

**Issue:** The REST spec references `Withdrawal` from consensus-specs but doesn't specify the unit.

Source spec (shanghai.md):
> the `amount` value is represented on the beacon chain as a little-endian value in units of **Gwei**

The REST spec's `Withdrawal` type in `ssz/types.md` shows `amount: uint64` with comment "Amount in Gwei", which is correct. But the OpenAPI type definition in `types/payload.yaml` doesn't specify the unit.

**Recommendation:** Add unit specification to the OpenAPI description for `Withdrawal.amount`.

#### ✅ Error Codes Mapped Correctly

| JSON-RPC Code | HTTP Status | Meaning |
|---------------|-------------|---------|
| -32602 | 400 | Invalid params |
| -32603 | 500 | Internal error |
| -38001 | 404 | Unknown payload |
| -38002 | 409 | Invalid forkchoice |
| -38003 | 422 | Invalid attributes |
| -38004 | 413 | Request too large |
| -38005 | 501 | Unsupported fork |

All mappings are appropriate and follow REST conventions.

#### ✅ Optional Field Semantics Correct

The `present: bool` pattern is well-implemented:

- `latest_valid_hash_present` + `latest_valid_hash` in `PayloadStatus`
- `payload_attributes_present` + `payload_attributes` in `ForkchoiceUpdatedRequest`
- `payload_id_present` + `payload_id` in `ForkchoiceUpdatedResponse`
- `withdrawals_present` + `withdrawals` in `ExecutionPayloadBody`

This correctly handles:
- `null` → `present: false`
- Value → `present: true`

---

### 3.2 Completeness

#### ✅ All Methods Present

All 8 methods from the Prague Engine API surface are covered.

#### ✅ Error Scenarios Documented

Each endpoint documents:
- 200 Success
- 400 Bad Request
- 401 Unauthorized
- 404 Not Found (where applicable)
- 409 Conflict (forkchoice)
- 413 Request Too Large
- 422 Unprocessable (attributes)
- 500 Internal Error
- 501 Unsupported Fork

#### ✅ Authentication Fully Specified

JWT authentication is documented in README.md with:
- Token generation examples
- Secret file format
- Time tolerance (±60 seconds)

#### 🟡 N4: Missing Validation Rule Documentation

**Issue:** Some validation rules from the source specs aren't explicitly documented in the REST spec:

1. `engine_newPayloadV4` requires `executionRequests` to be ordered by `request_type`
2. `engine_forkchoiceUpdatedV3` requires `timestamp > parent.timestamp`
3. `getPayloadBodiesByRangeV1` requires `start >= 1` and `count >= 1`

**Recommendation:** Add validation requirements to endpoint descriptions or create a dedicated validation section.

#### 🟡 N5: SSZ List Max Sizes

**Issue:** Some max sizes in the REST spec differ from or aren't clearly aligned with JSON-RPC limits:

| Field | REST Spec | JSON-RPC |
|-------|-----------|----------|
| `MAX_BLOBS_REQUEST` | 128 | "at least 128" |
| `MAX_PAYLOAD_BODIES_REQUEST` | 32 | "at least 32" |
| `MAX_EXECUTION_REQUESTS` | 16 | Not specified |

**Recommendation:** Document that REST max sizes are minimums that implementations may exceed, or make them configurable.

#### ✅ Edge Cases Covered

- Empty blobs bundle (no blob transactions)
- Pre-Shanghai blocks (no withdrawals)
- Initial sync (zero hashes for safe/finalized)
- Missing blobs in getBlobs response
- Pruned blocks in getPayloadBodies response

---

### 3.3 Character (Design Quality)

#### ✅ REST Resource Design: Excellent

The URL structure is intuitive and noun-based:

```
/engine/v1/
├── payloads                    # Payload resource
│   ├── POST                    # Create/validate
│   ├── /{payload_id}          
│   │   └── GET                 # Retrieve by ID
│   └── /bodies
│       ├── /by-hash
│       │   └── POST            # Query by hash
│       └── /by-range
│           └── POST            # Query by range
├── forkchoice                  # Forkchoice resource
│   └── POST                    # Update state
├── blobs                       # Blob resource
│   └── POST                    # Query by hash
├── client
│   └── /version
│       └── GET                 # Client info
└── capabilities
    └── GET                     # Discovery
```

**Strengths:**
- Resources are nouns (`payloads`, `blobs`, `forkchoice`)
- Hierarchical structure (`payloads/bodies/by-hash`)
- Consistent path versioning (`/engine/v1/`)

#### ✅ HTTP Methods Appropriate

| Endpoint | Method | Idempotent | Safe | Appropriate |
|----------|--------|------------|------|-------------|
| Submit payload | POST | No | No | ✅ |
| Get payload | GET | Yes | Yes | ✅ |
| Update forkchoice | POST | No* | No | ✅ |
| Get bodies (hash) | POST | Yes | Yes | ✅** |
| Get bodies (range) | POST | Yes | Yes | ✅** |
| Get blobs | POST | Yes | Yes | ✅** |
| Get version | GET | Yes | Yes | ✅ |
| Get capabilities | GET | Yes | Yes | ✅ |

*Forkchoice updates have side effects (reorgs)
**POST justified due to request body size (documented)

#### ✅ SSZ Types Clean

The type hierarchy is well-organized:

```
Primitives
├── PayloadId (Bytes8)
├── ExecutionAddress (Bytes20)
├── Hash32 (Bytes32)
└── Root (Bytes32)

Containers
├── ForkchoiceState (fixed, 96 bytes)
├── PayloadStatus (variable)
├── PayloadAttributesV3 (variable)
├── BlobsBundleV1 (variable)
└── ...
```

Good separation of concerns between:
- `primitives.yaml` - Basic types
- `forkchoice.yaml` - Fork choice types
- `payload.yaml` - Payload types
- `blobs.yaml` - Blob types
- `bodies.yaml` - Body types
- `client.yaml` - Client info types

#### ✅ Consistent with Beacon APIs Patterns

| Aspect | Beacon APIs | Engine REST API | Match |
|--------|-------------|-----------------|-------|
| Versioning | Path-based (`/eth/v1/`) | Path-based (`/engine/v1/`) | ✅ |
| SSZ support | Optional | Required | ✅ Different but appropriate |
| Error format | JSON with `code`/`message` | Plain text | ✅ Simpler, appropriate |
| File structure | `apis/`, `types/`, `params/` | Same | ✅ |

#### ✅ Documentation Quality: High

- Clear README with quick start
- Complete SSZ type documentation with size calculations
- Migration guide from JSON-RPC
- Example workflows

#### ⚪ P1: Inconsistent Field Naming in Documentation

**Issue:** Some documentation uses camelCase (matching JSON-RPC) while SSZ fields use snake_case:

```yaml
# In docs
"headBlockHash" → head_block_hash
"latestValidHash" → latest_valid_hash
```

**Recommendation:** Use snake_case consistently throughout, with a mapping table for JSON-RPC migration.

#### ⚪ P2: Missing Example Values

**Issue:** Some OpenAPI schemas lack example values:

```yaml
# types/client.yaml - ClientVersion
code:
  type: string
  format: bytes
  maxLength: 4
  # Missing: example: "GE"
```

**Recommendation:** Add examples to all leaf schema fields.

#### ⚪ P3: Constants Should Be Separate

**Issue:** Constants are embedded in `primitives.yaml` but also duplicated in `blobs.yaml` and `bodies.yaml`.

**Recommendation:** Create `types/constants.yaml` as single source of truth.

#### ⚪ P4: Missing Timeout Recommendations

**Issue:** JSON-RPC specs specify timeouts for each method:
- `newPayload`: 8s
- `forkchoiceUpdated`: 8s
- `getPayload`: 1s
- `getPayloadBodies*`: 10s
- `getBlobs`: 1s
- `exchangeCapabilities`: 1s
- `getClientVersion`: 1s

The REST spec doesn't include timeout recommendations.

**Recommendation:** Add timeout guidance to each endpoint's description.

---

## 4. Recommendations (Prioritized)

### High Priority (Before v1.0 Release)

1. **Document semantic changes from JSON-RPC** (M1, M2)
   - Add explicit notes about `getClientVersion` dropping CL info parameter
   - Document `capabilities` becoming uni-directional with rationale

2. **Update MAX_BLOBS_PER_BLOCK** (M3)
   - Update to Prague value (or make fork-aware)
   - Ensure all maxItems annotations are consistent

3. **Add INVALID_BLOCK_HASH handling guidance** (N1)
   - Document backward compatibility approach

### Medium Priority (Post-release improvements)

4. **Add validation rules to endpoint docs** (N4)
   - Document ordering requirements for executionRequests
   - Document timestamp validation rules

5. **Clarify list size semantics** (N5)
   - Document whether max sizes are exact limits or minimums

6. **Add timeout recommendations** (P4)
   - Mirror JSON-RPC timeout values

### Low Priority (Nice to have)

7. **Standardize naming** (P1)
   - Use snake_case consistently

8. **Add missing examples** (P2)
   - Populate all schema examples

9. **Consolidate constants** (P3)
   - Create dedicated constants file

---

## 5. Comparison with Beacon APIs

| Aspect | Beacon APIs | Engine REST API | Notes |
|--------|-------------|-----------------|-------|
| **Encoding** | JSON default, SSZ optional | SSZ only | Engine API benefit: simpler, faster |
| **Error format** | JSON `{"code": N, "message": "..."}` | Plain text | Simpler for Engine API |
| **Versioning** | `/eth/v1/`, `/eth/v2/` | `/engine/v1/` | Consistent approach |
| **Optional fields** | JSON `null` | `present: bool` wrapper | Good SSZ adaptation |
| **Authentication** | None (public) | JWT (private) | Appropriate for use case |
| **Content negotiation** | Accept header for SSZ | SSZ mandatory | Simpler for Engine API |
| **Response wrapper** | `{"data": {...}}` | Direct response | Appropriate (internal API) |
| **Path structure** | `/eth/v1/beacon/...` | `/engine/v1/...` | Both well-organized |

**Overall:** The Engine REST API successfully adapts beacon-apis patterns for the internal CL↔EL communication use case. The main differences (SSZ-only, plain text errors, no data wrapper) are appropriate simplifications for a binary protocol between trusted parties.

---

## 6. Things Done Well

To be fair, here are the notable strengths:

1. **Clean optional field handling** - The `present: bool` + value pattern is elegant and avoids SSZ Union complexity

2. **Excellent documentation** - The `ssz/types.md` file with Python-style definitions and size calculations is exceptional

3. **Comprehensive migration guide** - `docs/json-rpc-mapping.md` will be invaluable for implementers

4. **Thoughtful REST design** - URL structure is intuitive, HTTP methods are appropriate, error codes map well

5. **Good file organization** - Following beacon-apis structure makes the spec familiar to Ethereum developers

6. **Justified design decisions** - `IMPLEMENTATION_PLAN.md` section 9 explains key choices (POST for queries, no Union types)

7. **Complete coverage** - All 8 methods, all fields, all error cases documented

8. **Practical examples** - `examples/workflow.md` showing full block production flow is useful

---

## 7. Conclusion

The Engine REST API specification is a well-crafted translation of the JSON-RPC Engine API to modern REST+SSZ principles. The design choices are sound, the documentation is thorough, and the implementation guidance is practical.

The issues identified are minor and do not block production use. Most relate to documentation completeness rather than fundamental design flaws.

**Recommendation:** Proceed with implementation after addressing the high-priority items. The spec provides a solid foundation for a more efficient CL↔EL communication protocol.

---

*Review completed by independent analysis of spec against source materials.*
