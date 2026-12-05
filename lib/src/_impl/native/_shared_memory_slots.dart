import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../xplat/_shared_memory_slots_base.dart'
    hide createSharedMemorySlotsFromHandle, createSharedMemorySlots;
import '_typedefs.dart';

part '_shared_memory_slots_rw.dart';

SharedMemorySlots? createSharedMemorySlotsFromHandle(
        PlatformSharedMem? handle) =>
    ReadOnlySharedMemorySlotsImpl.fromHandle(handle);

/// Worker-side Read-Only implementation of [SharedMemorySlots] backed by `dart:ffi` [Pointer<Int32>].
class ReadOnlySharedMemorySlotsImpl implements SharedMemorySlots {
  /// Reconstructs a worker-side read-only [SharedMemorySlots] view from a native memory pointer address.
  static ReadOnlySharedMemorySlotsImpl? fromHandle(PlatformSharedMem? handle) {
    if (handle is! PlatformSharedMem || handle == 0) return null;
    return ReadOnlySharedMemorySlotsImpl._(
        Pointer<Int32>.fromAddress(handle), 0x7FFFFFFF);
  }

  /// Internal constructor for subclassing.
  ReadOnlySharedMemorySlotsImpl._(this._pointer, this.capacity);

  @override
  bool get isSupported => true;

  @override
  final int capacity;

  final Pointer<Int32> _pointer;

  @override
  bool isCanceled(int slot, int generation) {
    if (slot < 0 || slot >= capacity) return false;
    return _pointer[slot] == -generation;
  }

  @override
  int getValue(int slot) {
    if (slot < 0 || slot >= capacity) return 0;
    return _pointer[slot];
  }

  @override
  void dispose() {}
}
