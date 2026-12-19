import 'package:squadron/src/_impl/native/_shared_memory.dart' as impl;
import 'package:squadron/src/_impl/xplat/_shared_memory.dart';

import '_stub.dart' as base;

class SharedMem implements base.SharedMem {
  SharedMem() : this._(impl.allocateSharedMemory(2));

  SharedMem._(this._m) {
    if (_m == null) {
      throw 'Unexpected null pointer address';
    }
  }

  final SharedMemory? _m;

  @override
  bool get isSupported => true;

  @override
  Object? serialize() => _m?.serialize();

  static SharedMem? deserialize(Object? handle) =>
      SharedMem._(impl.createSharedMemoryFromHandle(handle));

  static bool checkHandle(Object? handle) => (handle is int) && (handle != 0);

  @override
  void write(int idx, int value) => _m![idx] = value;

  @override
  int read(int idx) => _m![idx];

  @override
  void inc(int idx) => _m![idx] = _m[idx] + 1;
}
