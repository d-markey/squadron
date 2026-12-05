import '_shared_memory_slots_base.dart';
import '_shared_memory_slots_fallback.dart'
    if (dart.library.io) '../native/_shared_memory_slots.dart'
    if (dart.library.html) '../web/_shared_memory_slots.dart'
    if (dart.library.js) '../web/_shared_memory_slots.dart'
    if (dart.library.js_interop) '../web/_shared_memory_slots.dart' as impl;
import '_typedefs.dart';

export '_shared_memory_slots_base.dart' show SharedMemorySlots;

/// Helper to create a worker-side Read-Only shared memory slots manager from a serialized handle.
/// Returns `null` if [handle] is `null`.
SharedMemorySlots? createSharedMemorySlotsFromHandle(
        PlatformSharedMem? handle) =>
    impl.createSharedMemorySlotsFromHandle(handle);
