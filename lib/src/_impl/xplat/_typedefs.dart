import 'dart:async';

typedef PlatformThread = Object;
typedef PlatformChannel = Object;
typedef PlatformThreadHook = FutureOr<void> Function(PlatformThread);
typedef PlatformSharedMem = Object;
