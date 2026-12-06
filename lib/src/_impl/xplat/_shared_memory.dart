/// Allocates shared memory for [capacity] 32-bit integer slots.
SharedMemory? allocateSharedMemory(int capacity) => null;

/// Reconstructs shared memory from serialized handle.
SharedMemory? createSharedMemoryFromHandle(Object? handle) => null;

/// Cross-platform abstraction for 32-bit integer shared memory storage.
abstract class SharedMemory {
  /// Whether shared memory is supported on the current platform.
  bool get isSupported;

  /// Total slot capacity.
  int get capacity;

  /// Reads raw 32-bit integer value at [index].
  int operator [](int index);

  /// Writes raw 32-bit integer value at [index].
  void operator []=(int index, int value);

  /// Atomically compares value at [index] with [expected] and replaces with [newValue] if equal.
  /// Returns the original value stored at [index].
  int compareExchange(int index, int expected, int newValue);

  /// Serializes the shared memory handle.
  Object? serialize();

  /// Releases resources.
  void dispose();
}
