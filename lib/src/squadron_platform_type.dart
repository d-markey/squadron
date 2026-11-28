enum SquadronPlatformType {
  unknown('Unknown'),
  vm('Dart VM'),
  js('JavaScript'),
  wasm('Web Assembly');

  const SquadronPlatformType(this.label);

  final String label;

  bool get isVm => this == vm;
  bool get isJs => this == js;
  bool get isWasm => this == wasm;
  bool get isWeb => isJs || isWasm;

  static SquadronPlatformType? tryParse(String label) {
    label = label.toLowerCase();
    if (label == js.label.toLowerCase()) return js;
    if (label == wasm.label.toLowerCase()) return wasm;
    if (label == vm.label.toLowerCase()) return vm;
    if (label == unknown.label.toLowerCase()) return unknown;
    return null;
  }

  @override
  String toString() => label;
}

enum SquadronOSType {
  unknown,
  windows,
  linux,
  fuchsia,
  macos,
  android,
  ios,
  web
}
