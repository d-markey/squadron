import 'dart:convert';
import 'dart:typed_data';

import '../squadron_singleton.dart';
import '../utils.dart';
import 'serialization_context.dart';

class IdentityAwareBinaryConverter {
  IdentityAwareBinaryConverter()
      : _context = SerializationContext(squadron.identical);

  final SerializationContext _context;

  void clearContext() => _context.clearContext();

  Uint8List serialize(dynamic value) {
    _context.clearContext();
    final builder = BytesBuilder();
    final collectionIndexMap = <Object, int>{};

    bool writeRef(Object val) {
      final existingIndex = collectionIndexMap[val];
      if (existingIndex != null) {
        builder.addByte(Tags.$ref);
        _writeUleb128(builder, existingIndex);
        return true;
      } else {
        collectionIndexMap[val] = collectionIndexMap.length;
        return false;
      }
    }

    void writeValue(dynamic val) {
      switch (val) {
        case null:
          builder.addByte(Tags.$null);

        case bool():
          builder.addByte(val ? Tags.$true : Tags.$false);

        case int():
          builder.addByte(Tags.$int);
          _writeUleb128(builder, _encodeZigZag(val));

        case double():
          builder.addByte(Tags.$double);
          final bd = ByteData(8);
          bd.setFloat64(0, val, Endian.little);
          builder.add(bd.buffer.asUint8List());

        case String():
          builder.addByte(Tags.$string);
          final utf8Bytes = utf8.encode(val);
          _writeUleb128(builder, utf8Bytes.length);
          builder.add(utf8Bytes);

        case TypedData():
          if (!writeRef(val)) {
            builder.addByte(Tags.$typedData);
            final kind = _getTypedDataKind(val);
            builder.addByte(kind.code);
            _writeUleb128(builder, val.lengthInBytes);
            builder.add(
                val.buffer.asUint8List(val.offsetInBytes, val.lengthInBytes));
          }

        case Iterable() || Map():
          if (!writeRef(val)) {
            if (val is Map) {
              builder.addByte(Tags.$map);
              _writeUleb128(builder, val.length);
              for (var entry in val.entries) {
                writeValue(entry.key);
                writeValue(entry.value);
              }
            } else {
              val as Iterable;
              builder.addByte((val is Set) ? Tags.$set : Tags.$list);
              _writeUleb128(builder, val.length);
              for (var item in val) {
                writeValue(item);
              }
            }
          }

        default:
          throw ArgumentError(
              'Unsupported type for binary serialization: ${val.runtimeType}');
      }
    }

    writeValue(value);
    return builder.toBytes();
  }

  dynamic deserialize(Uint8List bytes) {
    final offset = _ReaderOffset(0);
    final decodedCollections = <Object>[];

    late final dynamic Function() readValue;
    readValue = () {
      if (offset.value >= bytes.length) {
        throw FormatException('Unexpected end of binary data');
      }
      final tag = bytes[offset.value++];
      return switch (tag) {
        Tags.$null => null,
        Tags.$true => true,
        Tags.$false => false,
        Tags.$int => _decodeZigZag(_readUleb128(bytes, offset)),
        Tags.$double => _readDouble(bytes, offset),
        Tags.$string => _readString(bytes, offset),
        Tags.$typedData => _readTypedData(bytes, offset, decodedCollections),
        Tags.$map => _readMap(bytes, offset, readValue, decodedCollections),
        Tags.$set => _readSet(bytes, offset, readValue, decodedCollections),
        Tags.$list => _readList(bytes, offset, readValue, decodedCollections),
        Tags.$ref => _readRef(bytes, offset, decodedCollections),
        _ => throw FormatException('Unknown binary type tag: ${tag.hex}'),
      };
    };

    return readValue();
  }

  // ZigZag encoding for signed integers
  static int _encodeZigZag(int value) =>
      (value >= 0) ? (value * 2) : (-value * 2) - 1;
  static int _decodeZigZag(int value) =>
      ((value & 1) == 0) ? (value ~/ 2) : -((value + 1) ~/ 2);

  // ULEB128 encode
  static void _writeUleb128(BytesBuilder builder, int value) {
    while (true) {
      final byte = value & 0x7F;
      value >>= 7;
      if (value == 0) {
        builder.addByte(byte);
        break;
      } else {
        builder.addByte(byte | 0x80);
      }
    }
  }

  // ULEB128 decode
  static int _readUleb128(Uint8List bytes, _ReaderOffset offset) {
    var result = 0, shift = 0, bytesRead = 0;
    while (true) {
      if (offset.value >= bytes.length) {
        throw FormatException(
            'Unexpected end of binary data while reading ULEB128');
      }
      final byte = bytes[offset.value++];
      bytesRead++;
      if (bytesRead > 9) {
        throw FormatException('ULEB128 integer too large or corrupt stream');
      }
      result |= (byte & 0x7F) << shift;
      if ((byte & 0x80) == 0) {
        break;
      }
      shift += 7;
    }
    return result;
  }

  static dynamic _readRef(
    Uint8List bytes,
    _ReaderOffset offset,
    List<Object> decodedCollections,
  ) {
    final refIndex = _readUleb128(bytes, offset);
    if (refIndex >= decodedCollections.length) {
      throw FormatException('Invalid collection reference index: $refIndex');
    }
    return decodedCollections[refIndex];
  }

  static List _readList(
    Uint8List bytes,
    _ReaderOffset offset,
    dynamic Function() readValue,
    List<Object> decodedCollections,
  ) {
    final length = _readUleb128(bytes, offset);
    final list = <dynamic>[];
    decodedCollections.add(list);
    for (int i = 0; i < length; i++) {
      list.add(readValue());
    }
    return list;
  }

  static Set _readSet(
    Uint8List bytes,
    _ReaderOffset offset,
    dynamic Function() readValue,
    List<Object> decodedCollections,
  ) {
    final length = _readUleb128(bytes, offset);
    final set = <dynamic>{};
    decodedCollections.add(set);
    for (int i = 0; i < length; i++) {
      set.add(readValue());
    }
    return set;
  }

  static Map _readMap(
    Uint8List bytes,
    _ReaderOffset offset,
    dynamic Function() readValue,
    List<Object> decodedCollections,
  ) {
    final length = _readUleb128(bytes, offset);
    final map = <dynamic, dynamic>{};
    decodedCollections.add(map);
    for (int i = 0; i < length; i++) {
      final key = readValue();
      final val = readValue();
      map[key] = val;
    }
    return map;
  }

  static TypedData _readTypedData(
    Uint8List bytes,
    _ReaderOffset offset,
    List<Object> decodedCollections,
  ) {
    final kindCode = bytes[offset.value++];
    final lengthInBytes = _readUleb128(bytes, offset);
    if (offset.value + lengthInBytes > bytes.length) {
      throw FormatException('Unexpected end of binary data for TypedData');
    }
    final rawBytes = bytes.sublist(offset.value, offset.value + lengthInBytes);
    offset.value += lengthInBytes;

    final typedData = _createTypedData(kindCode, rawBytes);
    decodedCollections.add(typedData);
    return typedData;
  }

  static String _readString(Uint8List bytes, _ReaderOffset offset) {
    final length = _readUleb128(bytes, offset);
    if (offset.value + length > bytes.length) {
      throw FormatException('Unexpected end of binary data for string');
    }
    final strBytes = bytes.sublist(offset.value, offset.value + length);
    offset.value += length;
    return utf8.decode(strBytes);
  }

  static double _readDouble(Uint8List bytes, _ReaderOffset offset) {
    if (offset.value + 8 > bytes.length) {
      throw FormatException('Unexpected end of binary data for double');
    }
    final bd = ByteData.sublistView(bytes, offset.value, offset.value + 8);
    offset.value += 8;
    return bd.getFloat64(0, Endian.little);
  }
}

class _ReaderOffset {
  _ReaderOffset(this.value);
  int value;
}

sealed class Tags {
  static const $null = 0x01;
  static const $true = 0x02;
  static const $false = 0x03;
  static const $int = 0x04;
  static const $double = 0x05;
  static const $string = 0x06;
  static const $map = 0x07;
  static const $set = 0x08;
  static const $list = 0x09;
  static const $typedData = 0x0A;
  static const $ref = 0xFF;
}

enum TypedDataKind {
  uint8(0x01),
  int8(0x02),
  uint8Clamped(0x03),
  int16(0x04),
  uint16(0x05),
  int32(0x06),
  uint32(0x07),
  int64(0x08),
  uint64(0x09),
  float32(0x0A),
  float64(0x0B),
  byteData(0x0C);

  const TypedDataKind(this.code);
  final int code;
}

TypedDataKind _getTypedDataKind(TypedData val) => switch (val) {
      Int8List() => TypedDataKind.int8,
      Uint8ClampedList() => TypedDataKind.uint8Clamped,
      Uint8List() => TypedDataKind.uint8,
      Int16List() => TypedDataKind.int16,
      Uint16List() => TypedDataKind.uint16,
      Int32List() => TypedDataKind.int32,
      Uint32List() => TypedDataKind.uint32,
      Int64List() => TypedDataKind.int64,
      Uint64List() => TypedDataKind.uint64,
      Float32List() => TypedDataKind.float32,
      Float64List() => TypedDataKind.float64,
      ByteData() => TypedDataKind.byteData,
      _ => throw UnsupportedError('Unsupported TypedData: ${val.runtimeType}'),
    };

TypedData _createTypedData(int kindCode, Uint8List rawBytes) =>
    switch (kindCode) {
      0x01 => rawBytes,
      0x02 => Int8List.sublistView(rawBytes),
      0x03 => Uint8ClampedList.sublistView(rawBytes),
      0x04 => Int16List.sublistView(rawBytes),
      0x05 => Uint16List.sublistView(rawBytes),
      0x06 => Int32List.sublistView(rawBytes),
      0x07 => Uint32List.sublistView(rawBytes),
      0x08 => Int64List.sublistView(rawBytes),
      0x09 => Uint64List.sublistView(rawBytes),
      0x0A => Float32List.sublistView(rawBytes),
      0x0B => Float64List.sublistView(rawBytes),
      0x0C => ByteData.sublistView(rawBytes),
      _ =>
        throw UnsupportedError('Unsupported TypedData kind: ${kindCode.hex}'),
    };
