import 'dart:io';
import 'dart:isolate';

import 'package:meta/meta.dart';

import '../../converters/cast_converter.dart';
import '../../squadron_platform_type.dart';
import '../../utils.dart';
import '../../worker/worker_channel_type.dart';

/// threadIDs may not be unique on VM...
final threadId = Isolate.current.hashCode.hex;

final numberOfProcessors = Platform.numberOfProcessors;

const platformConverter = CastConverter.instance;

const platformType = SquadronPlatformType.vm;

const channelType = WorkerChannelType.inProc;

final osType = switch (Platform.operatingSystem) {
  'windows' => SquadronOSType.windows,
  'linux' => SquadronOSType.linux,
  'fuchsia' => SquadronOSType.fuchsia,
  'macos' => SquadronOSType.macos,
  'android' => SquadronOSType.android,
  'ios' => SquadronOSType.ios,
  _ => SquadronOSType.unknown
};

@internal
bool isSameInstance(Object a, Object b) => identical(a, b);
