import 'dart:js_interop';

import '../xplat/_shared_memory_slots_base.dart'
    hide createSharedMemorySlotsFromHandle, createSharedMemorySlots;
import '_patch.dart';
import '_typedefs.dart';

part '_shared_memory_slots_rw.dart';

SharedMemorySlots? createSharedMemorySlotsFromHandle(
        PlatformSharedMem? handle) =>
    ReadOnlySharedMemorySlotsImpl.fromHandle(handle);

/// Worker-side Read-Only implementation of [SharedMemorySlots] backed by JS [SharedArrayBuffer] & [Atomics].
class ReadOnlySharedMemorySlotsImpl implements SharedMemorySlots {
  /// Reconstructs a worker-side read-only [SharedMemorySlots] view from JS [SharedArrayBuffer] handle.
  static ReadOnlySharedMemorySlotsImpl? fromHandle(PlatformSharedMem? handle) {
    if (!_supported) return null;
    final sab =
        handle.isA<PlatformSharedMem>() ? (handle as PlatformSharedMem) : null;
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
