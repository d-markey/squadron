import '_shared_memory.dart'
    if (dart.library.io) '../native/_shared_memory.dart'
    if (dart.library.html) '../web/_shared_memory.dart'
    if (dart.library.js) '../web/_shared_memory.dart'
    if (dart.library.js_interop) '../web/_shared_memory.dart' as impl;
import '_shared_memory_slots_base.dart';

export '_shared_memory_slots_base.dart' show SharedMemorySlots;

/// Helper to create a worker-side Read-Only shared memory slots manager from a serialized handle.
/// Returns `null` if [handle] is `null`.
SharedMemorySlots? createSharedMemorySlotsFromHandle(Object? handle) {
  final memory = impl.createSharedMemoryFromHandle(handle);
  return (memory != null && memory.isSupported)
      ? ReadOnlySharedMemorySlotsImpl(memory)
      : null;
}
