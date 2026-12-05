import '_shared_memory_slots_base.dart';
import '_typedefs.dart';

SharedMemorySlots? createSharedMemorySlotsFromHandle(
        PlatformSharedMem? handle) =>
    SharedMemorySlotsFallback.fromHandle(handle);

ReadWriteSharedMemorySlots createSharedMemorySlots({required int capacity}) =>
    const SharedMemorySlotsFallback();
