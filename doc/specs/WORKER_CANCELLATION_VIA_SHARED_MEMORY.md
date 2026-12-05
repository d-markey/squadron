# Web Worker & Isolate Cancellation via Shared Memory (SharedArrayBuffer & Native Pointers)

This specification defines the architecture, data structures, and protocol for zero-latency cancellation token signals across Web Workers (`SharedArrayBuffer` + `Atomics`) and VM Isolates (`dart:ffi` Native Pointers), bounded by worker-level `maxParallel` concurrency settings.

---

## 1. Overview & Objective

In Squadron today, token cancellation relies on asynchronous event-loop messaging (`postMessage()` on Web, `SendPort.send()` on Native VM). When a worker is executing a heavy synchronous CPU computation, its event loop is blocked and cannot process incoming cancellation messages. Consequently, `token.throwIfCanceled()` calls inside the worker's execution loop remain unflagged until the current synchronous workload finishes.

This specification introduces **shared memory cancellation flags**:
- **Web Platform**: Using `SharedArrayBuffer` and `Atomics`.
- **Native VM Platform**: Using `dart:ffi` native memory pointers (`Pointer<Int32>`).

By sharing an array of integer flags between the caller and worker threads, cancellation checks become **synchronous `O(1)` memory reads** with zero event-loop latency.

---

## 2. Token Lifetime, One-Time Handshake & Slot Protocol

### 2.1 One-Time Initialization Handshake
Shared memory handles (`SharedArrayBuffer` on Web, `pointer.address` on VM) are **transferred exactly once** when a worker channel is initialized (`openChannel()` / `WorkerRequest.start`):

```
Main Thread                                                  Worker Thread
     |                                                             |
     |---- Start Request (Contains SAB / Pointer Address) -------->|  (One-time initialization)
     |                                                             |  Worker creates Int32Array view
     |                                                             |
     |---- User Command 1 (slot: 3, gen: 1) ---------------------->|  (Subsequent requests pass
     |---- User Command 2 (slot: 5, gen: 1) ---------------------->|   slot int + generation int)
```

Subsequent service invocations (`sendRequest`, `sendStreamingRequest`) **do not** send memory handles. They pass the 4-byte `slot` integer index and 4-byte `generation` integer in the `WorkerRequest` payload header.

---

## 3. Dual-Sided Cancellation Token Managers

Token management and serialization are divided into distinct caller-side and worker-side responsibilities:

```
+-------------------------------------------------------------------------------+
|                           Main (Caller) Thread                                |
|                                                                               |
|  CallerCancelationTokenManager                                                |
|  - Manages heterogeneous channels (InProc, IPC, Web).                         |
|  - Evaluates channel.supportsSharedMemory + platform capabilities.           |
|  - Serializes token:                                                          |
|      Shared Memory Enabled  --> [slot, generation]                            |
|      Shared Memory Disabled --> [id, exception]                              |
+------------------------------------+------------------------------------------+
                                     |
                               WorkerRequest
                                     |
+------------------------------------+------------------------------------------+
|                           Worker Thread / Isolate                             |
|                                                                               |
|  WorkerCancelationTokenManager                                                |
|  - Initialized ONCE at worker startup.                                        |
|  - Configured with a SINGLE fixed mechanism:                                  |
|      Shared Memory Mode  --> Reads memory[slot] == -generation                |
|      Fallback Mode       --> Listens for WorkerRequest.cancel() messages      |
+-------------------------------------------------------------------------------+
```

### 3.1 Caller-Side `CallerCancelationTokenManager`
A client application may instantiate multiple workers using different transport channels concurrently:
- **Worker A** uses `_InProcChannel` (supports shared memory via `dart:ffi`).
- **Worker B** uses `_IpcChannel` (sidecar process, does NOT support shared memory).
- **Worker C** uses `_WebChannel` (supports shared memory if COOP/COEP headers exist).

Therefore, the main thread's `CallerCancelationTokenManager` handles **heterogeneous mechanisms**:
1. **Serialization**: When building a `WorkerRequest`, `CallerCancelationTokenManager.serialize(token, channel)` inspects `channel.supportsSharedMemory` and runtime capabilities.
   - **Shared Memory Mode**: Allocates `(slot, generation)` tuple, writes `+generation` to memory, and serializes payload as `[slot, generation]`.
   - **Fallback Mode**: Generates string `id`, attaches fallback `onCanceled` channel message listener, and serializes payload as `[id, exception]`.
2. **Reference Counting**: Maintains caller-side `refCount` per token, decrementing `refCount` **only when worker channel completion responses arrive**.

### 3.2 Worker-Side `WorkerCancelationTokenManager`
When a worker isolate/process starts up, its transport channel type and platform capability are **fixed for its entire lifespan**:
- A Web Worker with COOP/COEP will **only** receive `[slot, generation]` payloads.
- An IPC sidecar worker will **only** receive `[id, exception]` fallback payloads.
- An InProc VM Isolate worker will **only** receive `[slot, generation]` payloads.

Therefore, the worker-side `WorkerCancelationTokenManager` is configured at startup with a **single, fixed mechanism**:
- **Shared Memory Mode**: Deserializes `(slot, generation)` from request payload and checks `memory[slot] == -generation` synchronously.
- **Fallback Mode**: Maintains `_cancelTokens = <String, CancelationTokenReference>{}` and listens for `WorkerRequest.cancel()` messages over the channel.

---

## 4. Slot Lifecycle & Channel Completion Reference Counting

### 4.1 Generation Value Mapping
Each slot in the shared `Int32Array` or `Pointer<Int32>` holds a signed 32-bit integer matching the active generation $G$ ($1 \le G \le 2,147,483,647$):

* `Int32Array[slot] == +G`: Token is **active** (not canceled).
* `Int32Array[slot] == -G`: Token is **canceled**.
* `Int32Array[slot] == 0`: Slot is **idle / unallocated**.

### 4.2 Worker Evaluation Logic
A worker task executing for a request initialized with tuple `(slot, generation)`:

```dart
final val = memory[slot];
if (val == -generation) {
  // 1. CANCELED! Token was canceled for this exact generation.
  throw CanceledException();
} else if (val == generation) {
  // 2. ACTIVE. Task continues normal execution.
} else {
  // 3. RECYCLED / IDLE (val == 0 or val != generation && val != -generation).
  // The slot is idle or was reassigned.
}
```

### 4.3 Channel Completion Reference Counting vs. User Future Rejection
A critical architectural distinction exists between **user-facing Future rejection** and **internal `refCount` decrementing** (see Section 5.1 for details on main thread cancellation decoupling):

1. **Immediate User-Facing Future Rejection**:
   When user code cancels `token1`, the main thread's `Future` returned to the user by `worker.send()` **immediately aborts** with a `CanceledException`. User code is unblocked instantly.
2. **Channel-Bound `refCount` Decrementing**:
   The internal `refCount` in `CallerCancelationTokenManager` **MUST NOT** be decremented when `token1.cancel()` is called.
   - `refCount` is decremented **only when the worker channel receives the completion response** (success, error, or canceled) from the worker thread for that specific task.
   - If a worker task continues running for 5 seconds after cancellation before inspecting the token and finishing, `memory[slot]` **remains `-G` for those entire 5 seconds**.
   - Only when the worker task finishes and its channel response arrives on the main thread does `CallerCancelationTokenManager` decrement `refCount--`.
3. **Safe Slot Return to Free Pool**:
   When all channel completion responses for tasks using `token1` have arrived and `refCount` reaches `0`:
   - The slot is returned to `_freeSlots` via `releaseSlot(slot)`.
   - The memory slot retains its current integer value until reallocated to a new token, at which point `allocateSlot()` automatically increments its generation counter ($+nextGen$).

---

## 5. Main Thread Cancellation Decoupling & Rogue Worker Caveat

### 5.1 Asynchronous Decoupling
In Squadron, caller-side cancellation is decoupled from worker-side task completion (see Section 4.3):
1. When user code cancels a token, the main thread's `Future` returned by `worker.send()` **immediately aborts** with a `CanceledException`.
2. Main thread execution proceeds without waiting for worker threads to acknowledge or exit.

### 5.2 Rogue Worker Caveat
Cancellation in Squadron is **cooperative**:
- The worker thread must call `token.throwIfCanceled()` (or check `token.isCanceled`) at regular intervals during execution to interrupt processing.
- **Rogue Worker Loop**: If user worker code enters an infinite loop without inspecting the cancellation token, the worker thread will continue running indefinitely in the background until the worker is explicitly stopped/terminated.

---

## 6. Cross-Platform Shared Memory Abstraction (`SharedMemorySlots`) & Channel Capabilities

### 6.1 The `SharedMemorySlots` Interface & RW / RO Separation
A cross-platform abstraction (`_impl/xplat/_shared_memory_slots.dart` with conditional platform imports) wraps shared cancellation memory, strictly enforcing a Read-Write (RW) view for the main thread and a Read-Only (RO) view for worker threads:

```dart
/// Read-Only view of shared memory cancellation slots (used by worker threads).
abstract interface class SharedMemorySlots {
  /// Whether shared memory cancellation is supported by the runtime platform and channel.
  bool get isSupported;

  /// Total slot capacity.
  int get capacity;

  /// Checks if the slot is flagged as canceled (read synchronously by worker thread).
  bool isCanceled(int slot, int generation);

  /// Reads raw memory integer value at [slot].
  int getValue(int slot);

  /// Resets worker-side memory view.
  void dispose();
}

/// Read-Write extension of [SharedMemorySlots] (used by the main caller thread).
abstract interface class ReadWriteSharedMemorySlots implements SharedMemorySlots {
  /// Allocates a slot index from the fixed free slot pool and activates it with the next generation counter (+G).
  int allocateSlot();

  /// Releases a slot index back to the free pool.
  void releaseSlot(int slot);

  /// Sets the cancellation flag at [slot] to canceled (-generation).
  void setCanceled(int slot, int generation);

  /// Serializes the shared memory handle (e.g. SAB reference or FFI pointer address).
  dynamic serialize();
}
```

### 6.2 Channel Capability Matrix

| Channel Implementation | Runtime Platform | Shared Memory Support? | Memory Mechanism | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **`_WebChannel`** | Web (Browsers) | **YES** (if COOP/COEP) | `SharedArrayBuffer` + `Atomics` | Requires `self.crossOriginIsolated == true` |
| **`_InProcChannel`** | Native VM (Isolates) | **YES** | `dart:ffi` `Pointer<Int32>` | Isolates share the OS process address space |
| **`_IpcChannel`** | Native VM (Processes) | **NO** | *None (Fallback Only)* | Separate OS process heaps cannot share pointers |
| **`_DisconnectedChannel`**| All | **NO** | *None* | Disconnected state |

---

## 7. Worker-Level `maxParallel` & Concurrency Bounds

### 7.1 Implementing `maxParallel` on Base `Worker`
Currently, `maxParallel` is managed by `WorkerPool`. To bound cancellation memory deterministically, `maxParallel` should be implemented on the base `Worker` class (across both VM and Web):

1. **Client-Side Queue**:
   When `worker.send()` is called, if active tasks on that worker reach `maxParallel`, subsequent calls wait in a lightweight client-side queue before posting over the channel.
2. **Backpressure**:
   Prevents flooding browser `postMessage` queues or VM `SendPort` event ports.

### 7.2 Deterministic Memory Sizing
Memory sizing is fixed at construction time:
- Single Worker (`maxParallel = 50`): $100$ slots = **400 bytes** ($2 \times \text{maxParallel}$).
- Pool of 4 Workers (`maxWorkers = 4`, `maxParallel = 50`): $400$ slots = **1.6 KB**.

---

## 8. Web Platform: `SharedArrayBuffer` + `Atomics`

### 8.1 Memory Layout
A single `SharedArrayBuffer` backing an `Int32Array` is allocated on the main thread:
- `Int32Array[slotIndex] == +generation`: Token is **active** (not canceled).
- `Int32Array[slotIndex] == -generation`: Token is **canceled**.
- `Int32Array[slotIndex] == 0`: Slot is **idle / unallocated**.

---

## 9. VM Isolates Analysis: Shared Memory in Native Dart

### 9.1 `dart:ffi` Native Memory Pointers (`Pointer<Int32>`)
Dart VM Isolates running in the same OS process (`_InProcChannel`) share C heap memory allocated via `dart:ffi`:
1. `ffi.calloc` or `ffi.malloc` allocates a `Pointer<Int32>`.
2. The integer address of the pointer (`pointer.address`) is sent once to the worker isolate during `openChannel()`.
3. In the worker isolate, `Pointer<Int32>.fromAddress(address)` reconstructs direct read/write access to the exact same shared memory region!

---

## 10. Architecture & Channel Selection Flow

```
                                    Service Call: worker.send(token)
                                                   |
                                                   v
                                 CallerCancelationTokenManager.serialize(token, channel)
                                                   |
                                                   v
                            Channel supports shared memory & Platform supported?
                                            /                     \
                                       YES /                       \ NO
                                          v                         v
                       Payload: [slot, generation]           Payload: [id, exception]
                       - SAB (Web)                           - WorkerRequest.cancel()
                       - FFI Pointer (VM InProc)             - Channel message fallback
                                          |                         |
                                          +------------+------------+
                                                       |
                                                       v
                                            Worker executes task:
                                            token.throwIfCanceled()
```

---

## 11. Preliminary Implementation Plan (Phased Roadmap)

To ensure zero regressions and validate architectural building blocks before introducing raw memory buffers, implementation is divided into three phases.

### Phase 1: Prerequisites & Refactoring (Without Shared Memory)
In Phase 1, all new components, queuing mechanisms, and token manager architectures are introduced while operating strictly over fallback channel messaging (`supportsSharedMemory = false`).

1. **Worker-Level `maxParallel`**:
   - Add `maxParallel` property to base `Worker` class (defaulting to `50`).
   - Update `WorkerPool` so it feeds `maxParallel` from its `ConcurrencySettings` to created workers.
   - Implement client-side queuing on `Worker.send()` / `Worker.stream()` when active requests reach `maxParallel`.

2. **Channel Capabilities Contract**:
   - Add `bool get supportsSharedMemory` getter to `Channel` interface.
   - Initial channel implementations (`_WebChannel`, `_InProcChannel`, `_IpcChannel`, `_DisconnectedChannel`) return `false`.

3. **Unified `SquadronCancelationToken`**:
   - Merge `CancelationTokenReference` and `SquadronCancelationToken` into a single unified internal class.
   - Include fields: `refCount`, `id`, `slot` (default `0`), and `generation` (default `1`).

4. **`CancelationTokenManager` & Token Deduplication**:
   - Create `CancelationTokenManager` for main thread and worker thread.
   - `Worker` instantiates a `CancelationTokenManager` by default; `WorkerPool` instantiates a shared `CancelationTokenManager` and passes it to all pool worker instances.
   - Remove legacy `wrap()` helper extension. Move token serialization (`serialize()`) and deserialization (`deserialize()`) into `CancelationTokenManager`.
   - Guarantee token identity deduplication: A given `CancelationToken` instance always resolves to the exact same `SquadronCancelationToken` and caller-side `refCount`.

### Phase 2: Worker `maxParallel` Activation
In Phase 2, tasks submitted to workers honor the `maxParallel` settings via a queue or a semaphore.

### Phase 3: Shared Memory Activation
In Phase 3, `SharedMemorySlots` is implemented for `_WebChannel` (`SharedArrayBuffer`) and `_InProcChannel` (`dart:ffi` `Pointer<Int32>`), activating zero-latency memory reads.

1. **`SharedMemorySlots` Abstraction**:
   - Define cross-platform `SharedMemorySlots` interface with methods: `isSupported`, `allocateSlot()`, `releaseSlot(slot)`, `setCanceled(slot, generation)`, `isCanceled(slot, generation)`, `getValue(slot)`, `serialize()`, `dispose()`.
   - Provide native implementation using `dart:ffi` (`Pointer<Int32>`) for VM isolates in `_InProcChannel`.
   - Provide web implementation using `SharedArrayBuffer` & `Int32Array` (with `Atomics`) when `crossOriginIsolated` is true for `_WebChannel`.
   - Provide fallback stub for unsupported platforms and channels (`_IpcChannel`, `_DisconnectedChannel`).

2. **One-Time Handshake & Token Manager Integration**:
   - Update worker initialization (`openChannel` / `WorkerRequest.start`) to transfer the serialized shared memory handle once during worker bootstrap.
   - Update `SquadronCancelationTokenManager` to manage `SharedMemorySlots` allocation, generation counters, and slot reuse.
   - Enable `supportsSharedMemory` on `_InProcChannel` and `_WebChannel` (when COOP/COEP headers and `SharedArrayBuffer` are active).

3. **Synchronous Memory Checks & Verification**:
   - Wire `SquadronCancelationToken.throwIfCanceled()` and `isCanceled` to inspect `SharedMemorySlots.isCanceled(slot, generation)` when shared memory is active.
   - Add unit and integration test coverage across native VM and web platforms to verify synchronous memory-flagged cancellation.
