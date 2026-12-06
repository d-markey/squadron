import '_shared_memory.dart';

/// Read-Only view of shared memory cancellation slots (used by worker threads).
abstract interface class SharedMemorySlots {
  static const fallback = _SharedMemorySlotsFallback._();

  /// Whether shared memory cancellation is supported by the runtime platform.
  bool get isSupported;

  /// Total slot capacity.
  int get capacity;

  /// Checks if the slot is flagged as canceled (`memory[slot] == -generation`).
  bool isCanceled(int slot, int generation);

  /// Reads raw memory integer value at [slot].
  int getValue(int slot);
}

/// Read-Write extension of [SharedMemorySlots] (used by the main caller thread).
abstract interface class ReadWriteSharedMemorySlots
    implements SharedMemorySlots {
  /// Allocates a slot index from the free slot pool and activates it with the next generation counter (+G).
  /// Returns a slot index >= 0, or -1 if no slots are available.
  int allocateSlot();

  /// Releases a slot index back to the free pool.
  void releaseSlot(int slot);

  /// Sets the cancellation flag at [slot] to canceled (`-generation`).
  void setCanceled(int slot, int generation);

  /// Serializes the shared memory handle (e.g. SAB reference or FFI pointer address).
  Object? serialize();

  /// Resets shared memory and releases caller-side resources.
  void dispose();
}

/// Worker-side Read-Only implementation of [SharedMemorySlots] backed by [SharedMemory].
class ReadOnlySharedMemorySlotsImpl implements SharedMemorySlots {
  ReadOnlySharedMemorySlotsImpl(this._memory);

  final SharedMemory _memory;

  @override
  bool get isSupported => _memory.isSupported;

  @override
  int get capacity => _memory.capacity;

  @override
  bool isCanceled(int slot, int generation) {
    if (slot < 0 || slot >= capacity) return false;
    return _memory[slot] == -generation;
  }

  @override
  int getValue(int slot) {
    if (slot < 0 || slot >= capacity) return 0;
    return _memory[slot];
  }
}

/// Main thread Read-Write implementation of [ReadWriteSharedMemorySlots] backed by [SharedMemory].
class ReadWriteSharedMemorySlotsImpl extends ReadOnlySharedMemorySlotsImpl
    implements ReadWriteSharedMemorySlots {
  ReadWriteSharedMemorySlotsImpl(super.memory) {
    for (var i = 0; i < capacity; i++) {
      _memory[i] = 0;
      _freeSlots.add(i);
    }
  }

  final List<int> _freeSlots = [];

  @override
  int allocateSlot() {
    if (_freeSlots.isEmpty) return -1;
    final slot = _freeSlots.removeLast();
    final currentVal = _memory[slot];
    var gen = currentVal.abs() + 1;
    if (gen <= 0 || gen > 0x7FFFFFFF) gen = 1;
    _memory[slot] = gen;
    return slot;
  }

  @override
  void releaseSlot(int slot) {
    if (slot < 0 || slot >= capacity) return;
    _freeSlots.add(slot);
  }

  @override
  void setCanceled(int slot, int generation) {
    if (slot < 0 || slot >= capacity) return;
    _memory.compareExchange(slot, generation, -generation);
  }

  @override
  Object? serialize() => _memory.serialize();

  @override
  void dispose() {
    _freeSlots.clear();
    _memory.dispose();
  }
}

/// Fallback / Unsupported implementation of [ReadWriteSharedMemorySlots].
class _SharedMemorySlotsFallback implements ReadWriteSharedMemorySlots {
  const _SharedMemorySlotsFallback._();

  @override
  final bool isSupported = false;

  @override
  final int capacity = 0;

  @override
  int allocateSlot() => -1;

  @override
  void releaseSlot(int slot) {}

  @override
  void setCanceled(int slot, int generation) {}

  @override
  bool isCanceled(int slot, int generation) => false;

  @override
  int getValue(int slot) => 0;

  @override
  Object? serialize() => null;

  @override
  void dispose() {}
}
