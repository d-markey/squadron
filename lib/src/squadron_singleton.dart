import '_impl/xplat/_platform.dart'
    if (dart.library.io) '_impl/native/_platform.dart'
    if (dart.library.html) '_impl/web/_platform.dart'
    if (dart.library.js) '_impl/web/_platform.dart'
    if (dart.library.js_interop) '_impl/web/_platform.dart' as impl;
import 'converters/converter.dart';
import 'squadron_platform_type.dart';
import 'worker/worker_channel_type.dart';

String get threadId => impl.threadId;
int get numberOfProcessors => impl.numberOfProcessors;

final squadron = Squadron.$default;

class Squadron {
  Squadron._();

  static final Squadron $default = Squadron._();

  static Squadron ambient = $default;

  /// Gets the current platform information.
  SquadronPlatformType get platformType => impl.platformType;
  WorkerChannelType get channelType => impl.channelType;
  SquadronOSType get osType => impl.osType;

  bool disableBrowserCache = false;

  bool Function(Object, Object) get identical => impl.isSameInstance;

  late Converter _converter = impl.platformConverter;

  /// Gets the current converter.
  Converter get converter => _converter;

  /// Sets the current converter. If [value] is `null`, the default converter
  /// will be restored. If the converter was updated, handlers registered with
  /// [onConverterChanged] will be notified of the change.
  set converter(Converter? value) {
    value ??= impl.platformConverter;
    if (_converter != value) {
      _converter = value;
      for (var handler in _converterChangeHandlers.values) {
        try {
          handler();
        } catch (_) {
          // ignore
        }
      }
    }
  }

  final _converterChangeHandlers = <Object, void Function()>{};

  /// Registers a callback that will be called whenever `converter` is changed.
  /// Returns an object that can be used to unregister the callback by passing
  /// it to [unregisterConverterChanged].
  Object onConverterChanged(void Function() handler) {
    final key = Object();
    _converterChangeHandlers[key] = handler;
    return key;
  }

  /// Unregisters a callback that was registered with [onConverterChanged].
  void unregisterConverterChanged(Object key) {
    _converterChangeHandlers.remove(key);
  }
}
