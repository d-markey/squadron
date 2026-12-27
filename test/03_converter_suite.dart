// ignore_for_file: file_names

import 'dart:math';
import 'dart:typed_data';

import 'package:squadron/squadron.dart';
import 'package:squadron/src/converters/identity_aware_binary_converter.dart'
    show IdentityAwareBinaryConverter;
import 'package:squadron/src/converters/lazy_in_place_list.dart'
    show LazyInPlaceList;
import 'package:squadron/src/converters/lazy_in_place_map.dart'
    show LazyInPlaceMap;
import 'package:test/test.dart';

import 'src/test_context.dart';
import 'src/utils.dart';

part '03_converter__cast.dart';
part '03_converter__context_aware.dart';
part '03_converter__identity_aware_binary.dart';
part '03_converter__list.dart';
part '03_converter__map.dart';
part '03_converter__num.dart';

Future<void> main() => TestContext.run(
      execute,
      mixedContext: false /* this test suite has no workers */,
    );

const testScript = '03_converter_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- LAZY COLLECTIONS', () {
      tc.group('- Lazy list', () {
        testLazyLists(tc);
      });

      tc.group('- Lazy map', () {
        testLazyMaps(tc);
      });
    });

    tc.group('- CONVERTERS', () {
      tc.test('- Type checks per platform', () async {
        // making sure those assumptions hold over time
        expect(1.1, isNotA<int>());
        expect(1.1, isA<double>());
        dynamic one = 1.0;
        expect(one, isA<double>());
        if (squadron.platformType.isJs) {
          expect(one, isA<int>());
          expect(one as int, 1);
        } else {
          expect(one, isNotA<int>());
          await expectLater(() => one as int, _throwsTypeError);
        }
      });

      tc.test('- Custom identity is not considered an identity', () {
        expect(Converter.isIdentity<int>(_asInt), isFalse);
      });

      testCastConverter(tc);
      testNumConverter(tc);
      testContextAwareConverter(tc);
      testIdentityAwareBinaryConverter(tc);

      tc.test('- Change default converter', () {
        final defaultConverter = squadron.converter;

        final converter = NumConverter();

        var success = false, called = 0;

        void check() {
          called++;
          success = (squadron.converter == converter);
        }

        final key = squadron.onConverterChanged(check);
        try {
          expect(success, isFalse);

          // update
          squadron.converter = converter;
          expect(success, isTrue);
          expect(called, 1);
          expect(squadron.converter, converter);

          // no change
          squadron.converter = converter;
          expect(success, isTrue);
          expect(called, 1);
          expect(squadron.converter, converter);

          // restore
          squadron.converter = defaultConverter;
          expect(success, isFalse);
          expect(called, 2);
          expect(squadron.converter, defaultConverter);

          // update again
          squadron.converter = CastConverter();
          expect(success, isFalse);
          expect(called, 3);
          expect(squadron.converter, isNot(converter));
          expect(squadron.converter, isNot(defaultConverter));

          // reset
          success = true;
          squadron.unregisterConverterChanged(key);
          squadron.converter = null;
          expect(success, isTrue);
          expect(called, 3);
          expect(squadron.converter, defaultConverter);
        } finally {
          squadron.unregisterConverterChanged(key);
          squadron.converter = defaultConverter;
        }
      });

      tc.test('- Converter listeners', () {
        final defaultConverter = squadron.converter;

        final converter = NumConverter();

        var called1 = 0, called2 = 0;

        void check1() => called1++;
        void check2() => called2++;

        final key1 = squadron.onConverterChanged(check1);
        final key2 = squadron.onConverterChanged(check2);
        try {
          // update
          squadron.converter = converter;
          expect(called1, 1);
          expect(called2, 1);

          // no change
          squadron.converter = converter;
          expect(called1, 1);
          expect(called2, 1);

          // restore
          squadron.converter = defaultConverter;
          expect(called1, 2);
          expect(called2, 2);

          // unregister
          squadron.unregisterConverterChanged(key1);

          // update again
          squadron.converter = CastConverter();
          expect(called1, 2);
          expect(called2, 3);

          squadron.unregisterConverterChanged(key1);
          squadron.unregisterConverterChanged(key2);
          squadron.converter = null;
          expect(called1, 2);
          expect(called2, 3);
        } finally {
          squadron.unregisterConverterChanged(key1);
          squadron.unregisterConverterChanged(key2);
          squadron.converter = defaultConverter;
        }
      });
    });
  });
}

final _listOfInts = [1, 2, 3, 4];
final _listOfIntsWithIntegralDouble = [1, 2, 3.toDouble(), 4];
final _listOfNullableInts = [1, 2, null, 4];

final _listOfDoubles = [1.1, 2.2, 3.3, 3.4];
final _listOfDoublesWithInt = [1.1, 2.2, 3.toInt(), 4.4];
final _listOfNullableDoubles = [1.1, 2.2, null, 4.4];

final _mapOfInts = {
  'one': 1,
  'two': 2,
  'three': 3,
};
final _mapOfNullableInts = {
  'one': 1,
  '': null,
  'three': 3,
};
final _mapOfIntsWithIntegralDouble = {
  'one': 1,
  'two': 2.toDouble(),
  'three': 3,
};

bool _isTypeError(Object ex) {
  if (ex is TypeError) return true;
  if (ex is WorkerException) {
    final msg = ex.message;
    return msg.contains('TypeError') || msg.contains('not a subtype');
  }
  return false;
}

final _throwsTypeError = anyOf(
    failsWith<TypeError>(),
    allOf(
      failsWith<WorkerException>(),
      anyOf(reports('TypeError'), reports('not a subtype')),
    ));
final _isInfinite = anyOf(double.infinity, double.negativeInfinity);

int _asInt(dynamic x) => x as int;

void _unexpectedSuccessIfNonJs(String message, [dynamic res]) {
  if (!squadron.platformType.isJs) {
    throw unexpectedSuccess(
        'Unexpected success on ${squadron.platformType.label}: $message', res);
  }
}

void _unexpectedFailureIfJs(String message, [dynamic ex]) {
  if (squadron.platformType.isJs) {
    throw unexpectedFailure(
        'Unexpected failure on ${squadron.platformType.label}: $message', ex);
  }
}
