sealed class TargetChannels {
  static const none = 0;

  @Deprecated('Use TargetChannels.inproc instead')
  static const vm = 1;
  static const inProc = 1;
  static const ipc = 2;
  static const js = 4;
  static const wasm = 8;

  static const web = js | wasm;
  static const all = inProc | js | wasm;
}

extension TargetChannelsExt on int {
  bool get hasInProc => (this & TargetChannels.inProc) != 0;
  bool get hasIpc => (this & TargetChannels.ipc) != 0;
  bool get hasVm => (this & (TargetChannels.inProc | TargetChannels.ipc)) != 0;
  bool get hasJs => (this & TargetChannels.js) != 0;
  bool get hasWasm => (this & TargetChannels.wasm) != 0;
  bool get hasWeb => (this & (TargetChannels.js | TargetChannels.wasm)) != 0;
}
