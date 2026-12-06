// ignore_for_file: file_names

import 'package:squadron/src/_impl/xplat/_shared_memory_slots_ro.dart';
import 'package:squadron/src/_impl/xplat/_shared_memory_slots_rw.dart';
import 'package:test/test.dart';

import 'src/test_context.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '09_shared_memory_slots_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- SHARED MEMORY SLOTS', () {
      tc.test('- Slot allocation and release (RW main thread)', () async {
        final slots = createSharedMemorySlots(capacity: 5);
        if (!slots.isSupported) {
          print('Shared Memory not supported');
          expect(slots.allocateSlot(), equals(-1));
          return;
        }

        expect(slots.capacity, equals(5));

        final allocated = <int>[];
        for (var i = 0; i < 5; i++) {
          final slot = slots.allocateSlot();
          expect(slot, greaterThanOrEqualTo(0));
          expect(slot, lessThan(5));
          expect(allocated.contains(slot), isFalse);
          allocated.add(slot);
        }

        // Capacity exhausted
        expect(slots.allocateSlot(), equals(-1));

        // Release one slot
        final releasedSlot = allocated.removeLast();
        slots.releaseSlot(releasedSlot);

        // Re-allocate
        final reallocatedSlot = slots.allocateSlot();
        expect(reallocatedSlot, equals(releasedSlot));

        slots.dispose();
      });

      tc.test('- Set active, set canceled, and isCanceled check', () async {
        final slots = createSharedMemorySlots(capacity: 10);
        if (!slots.isSupported) {
          print('Shared Memory not supported');
          return;
        }

        final slot = slots.allocateSlot();
        expect(slot, greaterThanOrEqualTo(0));

        // State after allocation is active for generation 1
        expect(slots.getValue(slot), equals(1));
        expect(slots.isCanceled(slot, 1), isFalse);

        // Mark canceled for generation 1
        slots.setCanceled(slot, 1);
        expect(slots.getValue(slot), equals(-1));
        expect(slots.isCanceled(slot, 1), isTrue);

        // Generation mismatch should not be reported as canceled
        expect(slots.isCanceled(slot, 2), isFalse);

        // Release slot (memory retains -1 until reallocated)
        slots.releaseSlot(slot);
        expect(slots.isCanceled(slot, 1), isTrue); // Old gen check

        slots.dispose();
      });

      tc.test('- Stale generation cancellation protection', () async {
        final slots = createSharedMemorySlots(capacity: 10);
        if (!slots.isSupported) {
          print('Shared Memory not supported');
          return;
        }

        final slot = slots.allocateSlot();
        expect(slots.getValue(slot), equals(1));

        // Release slot (memory retains 1)
        slots.releaseSlot(slot);
        expect(slots.getValue(slot), equals(1));

        // Late cancellation attempt for old generation 1 on released slot
        slots.setCanceled(slot, 1);
        expect(slots.getValue(slot), equals(-1));

        // Re-allocate (slot reused, generation increments to 2)
        final slot2 = slots.allocateSlot();
        expect(slot2, equals(slot));
        expect(slots.getValue(slot2), equals(2));

        // Late cancellation attempt for old generation 1 on reused slot
        slots.setCanceled(slot2, 1);
        expect(slots.getValue(slot2), equals(2)); // Must remain 2!

        slots.dispose();
      });

      tc.test('- Serialization and worker-side Read-Only view', () async {
        final mainSlots = createSharedMemorySlots(capacity: 10);
        if (!mainSlots.isSupported) {
          print('Shared Memory not supported');
          return;
        }

        final slot = mainSlots.allocateSlot();
        final gen = mainSlots.getValue(slot);
        expect(gen, equals(1));

        final handle = mainSlots.serialize();
        expect(handle, isNotNull);

        // Reconstruct worker-side Read-Only view
        final workerSlots = createSharedMemorySlotsFromHandle(handle)!;
        expect(workerSlots.isSupported, isTrue);
        expect(workerSlots.getValue(slot), equals(1));
        expect(workerSlots.isCanceled(slot, 1), isFalse);

        // Main thread cancels token (generation 1)
        mainSlots.setCanceled(slot, 1);

        // Worker thread reads canceled state synchronously!
        expect(workerSlots.getValue(slot), equals(-1));
        expect(workerSlots.isCanceled(slot, 1), isTrue);

        mainSlots.dispose();
      });

      tc.test('- Fallback implementation behavior', () async {
        final fallback = SharedMemorySlots.fallback;
        expect(fallback.isSupported, isFalse);
        expect(fallback.allocateSlot(), equals(-1));
        expect(fallback.isCanceled(0, 1), isFalse);
        expect(fallback.serialize(), isNull);
      });
    });
  });
}
