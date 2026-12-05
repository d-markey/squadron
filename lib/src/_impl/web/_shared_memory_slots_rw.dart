part of '_shared_memory_slots.dart';

ReadWriteSharedMemorySlots createSharedMemorySlots({required int capacity}) =>
    SharedMemorySlotsImpl.withCapacity(capacity) ?? SharedMemorySlotsFallback();

/// Main thread Read-Write implementation of [ReadWriteSharedMemorySlots] backed by JS [SharedArrayBuffer] & [Atomics].
class SharedMemorySlotsImpl extends ReadOnlySharedMemorySlotsImpl
    implements ReadWriteSharedMemorySlots {
  /// Allocates JS `SharedArrayBuffer` for [capacity] 32-bit integer slots.
  static SharedMemorySlotsImpl? withCapacity(int capacity) =>
      (ReadOnlySharedMemorySlotsImpl._supported && capacity > 0)
          ? SharedMemorySlotsImpl._(JSSharedArrayBuffer(capacity * 4))
          : null;

  /// Internal constructor.
  SharedMemorySlotsImpl._(super._sab) : super._() {
    for (var i = 0; i < capacity; i++) {
      JSAtomics.store(_view, i, 0);
      _freeSlots.add(i);
    }
  }

  final List<int> _freeSlots = [];

  @override
  int allocateSlot() {
    if (_freeSlots.isEmpty) return -1;
    final slot = _freeSlots.removeLast();
    final currentVal = JSAtomics.load(_view, slot);
    var gen = currentVal.abs() + 1;
    if (gen <= 0 || gen > 0x7FFFFFFF) gen = 1;
    JSAtomics.store(_view, slot, gen);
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
    JSAtomics.compareExchange(_view, slot, generation, -generation);
  }

  @override
  Object? serialize() => _sab;

  @override
  void dispose() {
    super.dispose();
    _freeSlots.clear();
  }
}
