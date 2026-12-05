# Process workers: side-car design notes

**Status:** Implementation design finalized
**Context:** Modeling a side-car VM worker hosted in a child process, preserving compatibility with `squadron_builder` and existing isolate-based workers.

## Conceptual Analysis

### Serialization vs. Marshaling
*   **Marshaling (User-land):** User responsibility for custom object conversion. `MarshalingContext` uses `SerializationContext` under the hood. 
*   **Serialization (System-land):** `SerializationContext` / `ContextAwareConverter` handles base types (ints, strings, bools, Maps, Lists, Sets). It is **identity-preserving** for these collections to ensure that shared instances in a request remain the same instance after deserialization.
*   **Wire Protocol:** Implemented via `IdentityAwareBinaryConverter`. It acts as the definitive wire-level serialization, performing identity-preservation (via implicit index tracking, see [BINARY_WIRE_SPEC.md](file:///C:/_Projects/github/squadron/doc/BINARY_WIRE_SPEC.md)) for base types using a compact, endian-independent binary format.

### Wire Channel vs. Squadron Channel
*   **Wire Channel (New):** The process-to-process transport layer. It is responsible for framing (length-prefix), multiplexing (via `channelId`), and routing.
*   **Squadron Channel (Existing):** Part of the protocol (handshake, streaming, cancellation, logging). The Wire Channel acts as the carrier for these internal Squadron channels.

## Implementation Structure
*   **Reorganization:** The native implementation folder (`lib/src/_impl/native/`) will be reorganized into `in_process/` (for isolate-based workers) and `ipc/` (for process-based sidecar workers) to maximize code reuse and architectural clarity.

## Implementation Plan & Sequence

1.  **Transport Layer (The "Pipe")**
    *   **Goal:** Establish a reliable, framed communication channel over `stdio`.
    *   **Tasks:** Define `ProcessTransport` interface. Implement `StdioTransport` as a byte-based binary stream using length-prefix framing. Create a `Multiplexer` to handle `channelId` assignment.
    *   **Verification:** Unit tests verifying message delivery, framing, and concurrent multiplexing.

2.  **Identity-Preserving Serialization (The "Wire Protocol")**
    *   **Goal:** Implement a compact, endian-independent binary converter.
    *   **Tasks:** Implement `IdentityAwareBinaryConverter` (based on `BINARY_WIRE_SPEC.md`). Maintain identity-tracking state for base types during serialization and deserialization via implicit index tracking.
    *   **Verification:** Unit tests for nested, complex, and cyclic graphs ensuring identical instances are restored post-deserialization.

3.  **Process-Worker Bridge (The "Glue")**
    *   **Goal:** Map Squadron protocols onto the Wire Channel.
    *   **Tasks:** Reorganize `lib/src/_impl/native/` into `in_process/` and `ipc/`. Implement process-specific `Channel` implementation in `ipc/`. Revise `EntryPoint` and `PlatformThread` definitions for IPC/Isolate disambiguation. Route `WorkerRequest` envelopes via `channelId`.
    *   **Verification:** Integration tests ensuring `WorkerRequest` -> Wire -> `WorkerRunner` -> Wire -> `WorkerResponse` loop works.

4.  **Host Side (The "Sidecar Host")**
    *   **Goal:** Bootstrap the worker in the child process.
    *   **Tasks:** Implement `ProcessWorkerRunner` (in `ipc/`). Register the `Channel` and bootstrap the service.
    *   **Verification:** Launch a managed child process, verify initialization, and clean shutdown.

5.  **Builder Integration**
    *   **Goal:** Automate generation of process client/host glue.
    *   **Tasks:** Author `SIDE_CAR_BUILDER.md`. Extend `squadron_builder` (in external repo) to support optional `ProcessWorker` generation.
    *   **Verification:** Generate code and verify compatibility with existing `squadron` runtime tests via `run_tests.bat` (or `./tool/run_tests.sh`).
