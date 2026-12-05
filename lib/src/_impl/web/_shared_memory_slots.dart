import 'dart:js_interop';

import '../xplat/_shared_memory_slots_base.dart';
import '_patch.dart';
import '_typedefs.dart';

part '_shared_memory_slots_rw.dart';

SharedMemorySlots? createSharedMemorySlotsFromHandle(Object? handle) =>
    ReadOnlySharedMemorySlotsImpl.fromHandle(handle);

/// Worker-side Read-Only implementation of [SharedMemorySlots] backed by JS [SharedArrayBuffer] & [Atomics].
class ReadOnlySharedMemorySlotsImpl implements SharedMemorySlots {
  /// Reconstructs a worker-side read-only [SharedMemorySlots] view from JS [SharedArrayBuffer] handle.
  static ReadOnlySharedMemorySlotsImpl? fromHandle(Object? handle) {
    if (!_supported || handle == null) return null;
    final sab = (handle is JSSharedArrayBuffer)
        ? handle
        : (handle.isA<JSSharedArrayBuffer>()
            ? (handle as JSSharedArrayBuffer)
            : null);
    return (sab != null) ? ReadOnlySharedMemorySlotsImpl._(sab) : null;
  }

  /// Internal constructor.
  ReadOnlySharedMemorySlotsImpl._(this._sab) : _view = JSInt32Array(_sab);

  static final bool _supported = $checkSharedMemorySupport();

  @override
  bool get isSupported => _supported;

  @override
  int get capacity => _view.length;

  final PlatformSharedMem _sab;
  final JSInt32Array _view;

  @override
  bool isCanceled(int slot, int generation) {
    if (slot < 0 || slot >= _view.length) return false;
    final val = JSAtomics.load(_view, slot);
    return val == -generation;
  }

  @override
  int getValue(int slot) {
    if (slot < 0 || slot >= _view.length) return 0;
    return JSAtomics.load(_view, slot);
  }

  @override
  void dispose() {}
}
