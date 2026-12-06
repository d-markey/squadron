import 'dart:js_interop';

import '../xplat/_shared_memory.dart';
import '_patch.dart';

final bool _supported = $checkSharedMemorySupport();

/// Allocates JS `SharedArrayBuffer` for [capacity] 32-bit integer slots.
SharedMemory? allocateSharedMemory(int capacity) {
  if (!_supported || capacity <= 0) return null;
  return WebSharedMemory._(JSSharedArrayBuffer(capacity * 4));
}

/// Reconstructs a worker-side shared memory view from JS `SharedArrayBuffer` handle.
SharedMemory? createSharedMemoryFromHandle(Object? handle) {
  if (!_supported || handle == null) return null;
  final sab = handle.isA<JSSharedArrayBuffer>()
      ? (handle as JSSharedArrayBuffer)
      : null;
  return (sab != null) ? WebSharedMemory._(sab) : null;
}

/// Web implementation of [SharedMemory] backed by JS [SharedArrayBuffer] & [Atomics].
class WebSharedMemory implements SharedMemory {
  WebSharedMemory._(this._sab) : _view = JSInt32Array(_sab);

  final JSSharedArrayBuffer _sab;
  final JSInt32Array _view;

  @override
  bool get isSupported => _supported;

  @override
  int get capacity => _view.length;

  @override
  int operator [](int index) {
    if (index < 0 || index >= _view.length) return 0;
    return JSAtomics.load(_view, index);
  }

  @override
  void operator []=(int index, int value) {
    if (index < 0 || index >= _view.length) return;
    JSAtomics.store(_view, index, value);
  }

  @override
  int compareExchange(int index, int expected, int newValue) {
    if (index < 0 || index >= _view.length) return 0;
    return JSAtomics.compareExchange(_view, index, expected, newValue);
  }

  @override
  Object? serialize() => _sab;

  @override
  void dispose() {}
}
