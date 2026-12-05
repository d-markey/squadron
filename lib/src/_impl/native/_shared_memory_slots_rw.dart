part of '_shared_memory_slots.dart';

ReadWriteSharedMemorySlots createSharedMemorySlots({required int capacity}) =>
    SharedMemorySlotsImpl.withCapacity(capacity) ?? SharedMemorySlotsFallback();

/// Main thread Read-Write implementation of [ReadWriteSharedMemorySlots] backed by `dart:ffi` [Pointer<Int32>].
class SharedMemorySlotsImpl extends ReadOnlySharedMemorySlotsImpl
    implements ReadWriteSharedMemorySlots {
  /// Allocates native memory for [capacity] 32-bit integer slots.
  static SharedMemorySlotsImpl? withCapacity(int capacity) {
    if (capacity <= 0) return null;
    final pointer = calloc<Int32>(capacity);
    if (pointer.address == 0) return null;
    return SharedMemorySlotsImpl._(pointer, capacity);
  }

  SharedMemorySlotsImpl._(super._pointer, super.capacity) : super._() {
    for (var i = 0; i < capacity; i++) {
      _pointer[i] = 0;
      _freeSlots.add(i);
    }
  }

  final List<int> _freeSlots = [];

  @override
  int allocateSlot() {
    if (_freeSlots.isEmpty) return -1;
    final slot = _freeSlots.removeLast();
    final currentVal = _pointer[slot];
    var gen = currentVal.abs() + 1;
    if (gen <= 0 || gen > 0x7FFFFFFF) gen = 1;
    _pointer[slot] = gen;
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
    if (_pointer[slot] == generation) {
      _pointer[slot] = -generation;
    }
  }

  @override
  PlatformSharedMem? serialize() => _pointer.address;

  @override
  void dispose() {
    super.dispose();
    _freeSlots.clear();
  }
}
