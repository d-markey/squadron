import '_shared_memory_slots_fallback.dart'
    if (dart.library.io) '../native/_shared_memory_slots.dart'
    if (dart.library.html) '../web/_shared_memory_slots.dart'
    if (dart.library.js) '../web/_shared_memory_slots.dart'
    if (dart.library.js_interop) '../web/_shared_memory_slots.dart' as impl;
import '_shared_memory_slots_base.dart';

export '_shared_memory_slots_base.dart' show ReadWriteSharedMemorySlots;

/// Helper to create a caller-side Read-Write shared memory slots manager.
ReadWriteSharedMemorySlots createSharedMemorySlots({required int capacity}) =>
    impl.createSharedMemorySlots(capacity: capacity);
