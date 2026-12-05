import '_typedefs.dart';

SharedMemorySlots? createSharedMemorySlotsFromHandle(
        PlatformSharedMem? handle) =>
    throw UnsupportedError('Shared memory is not available on this platforme');

ReadWriteSharedMemorySlots createSharedMemorySlots({required int capacity}) =>
    throw UnsupportedError('Shared memory is not available on this platforme');

/// Read-Only view of shared memory cancellation slots (used by worker threads).
abstract interface class SharedMemorySlots {
  /// Whether shared memory cancellation is supported by the runtime platform.
  bool get isSupported;

  /// Total slot capacity.
  int get capacity;

  /// Checks if the slot is flagged as canceled (`memory[slot] == -generation`).
  bool isCanceled(int slot, int generation);

  /// Reads raw memory integer value at [slot].
  int getValue(int slot);

  /// Resets memory view and releases worker-side resources.
  void dispose();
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
  PlatformSharedMem? serialize();
}

/// Fallback / Unsupported implementation of [ReadWriteSharedMemorySlots].
class SharedMemorySlotsFallback implements ReadWriteSharedMemorySlots {
  const SharedMemorySlotsFallback();

  static SharedMemorySlotsFallback? fromHandle(PlatformSharedMem? handle) =>
      const SharedMemorySlotsFallback();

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
  PlatformSharedMem? serialize() => null;

  @override
  void dispose() {}
}
