// ignore_for_file: file_names

import 'dart:async';

import 'package:squadron/src/_impl/xplat/_shared_memory_slots_base.dart'
    show SharedMemorySlots;
import 'package:squadron/src/_impl/xplat/_shared_memory_slots_ro.dart'
    show createSharedMemorySlotsFromHandle;
import 'package:squadron/src/_impl/xplat/_shared_memory_slots_rw.dart'
    show createSharedMemorySlots;
import 'package:test/test.dart';

import 'src/test_context.dart';
import 'test_delay.dart';
import 'test_extensions.dart';
import 'worker_services/shared_memory/shared_mem_service.dart';
import 'worker_services/shared_memory/shared_mem_service_worker.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '09_shared_memory_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- SHARED MEMORY SLOTS', () {
      tc.test('- Slot allocation -- force fallback', () async {
        final slots = createSharedMemorySlots(capacity: -1);
        expect(slots, equals(SharedMemorySlots.fallback));
      });

      tc.test('- Slot allocation and release (RW main thread)', () async {
        final slots = createSharedMemorySlots(capacity: 5);

        if (!slots.isSupported) {
          expect(slots.allocateSlot(), equals(-1));
        } else {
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
        }
      });

      tc.test('- Set active, set canceled, and isCanceled check', () async {
        final slots = createSharedMemorySlots(capacity: 10);
        if (slots.isSupported) {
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
        }
      });

      tc.test('- Out-of-bounds slots', () async {
        final slots = createSharedMemorySlots(capacity: 10);
        if (slots.isSupported) {
          // use all slots
          final usedSlots = <int>[];
          for (var i = 0; i < slots.capacity; i++) {
            final slot = slots.allocateSlot();
            usedSlots.add(slot);
            expect(slots.getValue(slot), 1);
            slots.setCanceled(slot, 1);
            expect(slots.getValue(slot), -1);
          }
          for (var slot in usedSlots) {
            slots.releaseSlot(slot);
          }

          // try to use invalid slots
          var invalidSlot = -1;
          expect(slots.getValue(invalidSlot), equals(0));
          slots.setCanceled(invalidSlot, 1);
          expect(slots.getValue(invalidSlot), equals(0));

          invalidSlot = 10;
          expect(slots.getValue(invalidSlot), equals(0));
          slots.setCanceled(invalidSlot, 1);
          expect(slots.getValue(invalidSlot), equals(0));

          // ensure valid slots were not impacted
          for (var slot = 0; slot < slots.capacity; slot++) {
            expect(slots.getValue(slot), -1);
          }

          slots.dispose();
        }
      });

      tc.test('- Stale generation cancellation protection', () async {
        final slots = createSharedMemorySlots(capacity: 10);
        if (slots.isSupported) {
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
        }
      });

      tc.test('- Serialization and worker-side Read-Only view', () async {
        final mainSlots = createSharedMemorySlots(capacity: 10);
        if (mainSlots.isSupported) {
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
        }
      });

      tc.test('- Fallback implementation behavior', () async {
        final fallback = SharedMemorySlots.fallback;
        expect(fallback.isSupported, isFalse);
        expect(fallback.allocateSlot(), equals(-1));
        expect(fallback.isCanceled(0, 1), isFalse);
        expect(fallback.serialize(), isNull);
      });
    });

    tc.group('- SHARED MEMORY SERVICE', () {
      tc.test('- Shared mem serialization/deserialization (same thread)', () {
        final slot = allocSharedMem();
        final handle = slot.serialize();
        expect(handle, slot.isSupported ? isNotNull : isNull);
        final dslot = deserializeSharedMem(handle);
        expect(dslot, slot.isSupported ? isNotNull : isNull);
      });

      tc.test(
          '- Check shared mem handle crosses thread boundaries',
          () => SharedMemWorker(tc).startAndRunTest((sm) async {
                final slot = allocSharedMem();
                final res = await sm.check(slot.serialize());
                expect(res, slot.isSupported);
              }));

      tc.test(
          '- Flip shared mem slot polling (CPU-bound thread)',
          () => SharedMemWorker(tc).startAndRunTest((sm) async {
                final slot = allocSharedMem();

                if (!slot.isSupported) return;

                var n = slot.read(0);
                expect(n, isZero);

                var gotOne = Completer();

                final completer = Completer<bool>();
                Future.delayed(TestDelay.resolution * 100, () {
                  if (!completer.isCompleted) {
                    completer
                        .completeError(TimeoutException('Flip test timed out'));
                  }
                });

                final timer = Timer.periodic(TestDelay.resolution, (t) async {
                  var n = slot.read(0);
                  if (n == 1) {
                    t.cancel();
                    await Future.delayed(TestDelay.resolution * 3);
                    var ctr = slot.read(1);
                    expect(ctr, isZero);
                    gotOne.complete();
                  }
                });

                gotOne.future.then((_) async {
                  await Future.delayed(TestDelay.resolution * 2);
                  var ctr = slot.read(1);
                  expect(ctr, isZero);
                  slot.write(0, 2);
                  await Future.delayed(TestDelay.resolution * 2);
                  ctr = slot.read(1);
                  expect(ctr, isPositive);
                  slot.write(0, 3);
                });

                Future.value(sm.flip(slot)).then((res) {
                  if (!completer.isCompleted) {
                    completer.complete(res);
                  }
                }, onError: (ex, st) {
                  if (!completer.isCompleted) {
                    completer.completeError(ex, st);
                  }
                });

                final res = await completer.future;

                timer.cancel();

                expect(res, isTrue);
                expect(gotOne.isCompleted, isTrue);
              }));
//
    });
  });
}
