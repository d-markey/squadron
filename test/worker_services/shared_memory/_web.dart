import 'dart:js_interop';

import 'package:squadron/src/_impl/web/_patch.dart';
import 'package:squadron/src/_impl/web/_shared_memory.dart' as impl;
import 'package:squadron/src/_impl/xplat/_shared_memory.dart';

import '_stub.dart' as base;

class SharedMem implements base.SharedMem {
  SharedMem() : this._(impl.allocateSharedMemory(2));

  SharedMem._(this._m) {
    if (isSupported && _m == null) {
      throw 'Unexpected null SharedArrayBuffer';
    }
  }

  final SharedMemory? _m;

  @override
  bool get isSupported => $checkSharedMemorySupport();

  @override
  Object? serialize() => _m?.serialize();

  static SharedMem? deserialize(Object? handle) =>
      SharedMem._(impl.createSharedMemoryFromHandle(handle));

  static bool checkHandle(Object? handle) =>
      handle?.isA<$JSSharedArrayBuffer>() ?? false;

  @override
  void write(int idx, int value) {
    if (_m == null) return;
    _m[idx] = value;
  }

  @override
  int read(int idx) {
    if (_m == null) return 0;
    return _m[idx];
  }

  @override
  void inc(int idx) {
    if (_m == null) return;
    _m[idx] = _m[idx] + 1;
  }
}
