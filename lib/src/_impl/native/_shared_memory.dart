import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../xplat/_shared_memory.dart';

/// Allocates native memory for [capacity] 32-bit integer slots.
SharedMemory? allocateSharedMemory(int capacity) {
  if (capacity <= 0) return null;
  final pointer = calloc<Int32>(capacity);
  if (pointer.address == 0) return null;
  return NativeSharedMemory._(pointer, capacity);
}

/// Reconstructs a worker-side shared memory view from a native memory pointer address.
SharedMemory? createSharedMemoryFromHandle(Object? handle) {
  if (handle is! int || handle == 0) return null;
  return NativeSharedMemory._(Pointer<Int32>.fromAddress(handle), 0x7FFFFFFF);
}

/// Native implementation of [SharedMemory] backed by `dart:ffi` [Pointer<Int32>].
class NativeSharedMemory implements SharedMemory {
  NativeSharedMemory._(this._pointer, this.capacity);

  final Pointer<Int32> _pointer;

  @override
  bool get isSupported => true;

  @override
  final int capacity;

  @override
  int operator [](int index) {
    if (index < 0 || index >= capacity) return 0;
    return _pointer[index];
  }

  @override
  void operator []=(int index, int value) {
    if (index < 0 || index >= capacity) return;
    _pointer[index] = value;
  }

  @override
  int compareExchange(int index, int expected, int newValue) {
    if (index < 0 || index >= capacity) return 0;
    final current = _pointer[index];
    if (current == expected) {
      _pointer[index] = newValue;
    }
    return current;
  }

  @override
  Object? serialize() => _pointer.address;

  @override
  void dispose() {}
}
