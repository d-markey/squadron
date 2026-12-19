class SharedMem {
  SharedMem() {
    throw UnsupportedError('Unsupported platform');
  }

  bool get isSupported => throw UnsupportedError('Unsupported platform');

  Object? serialize() => throw UnsupportedError('Unsupported platform');

  static SharedMem? deserialize(Object? handle) =>
      throw UnsupportedError('Unsupported platform');

  static bool checkHandle(Object? handle) =>
      throw UnsupportedError('Unsupported platform');

  void write(int idx, int value) =>
      throw UnsupportedError('Unsupported platform');

  int read(int idx) => throw UnsupportedError('Unsupported platform');

  void inc(int idx) => throw UnsupportedError('Unsupported platform');
}
