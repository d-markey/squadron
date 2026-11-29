import 'dart:io';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:squadron_build_hook/squadron_build_hook.dart';

void main(List<String> args) async {
  final token = CancelableToken();

  token.onCanceled.then((ex) {
    print('${ex.message}.');
    print('Cancelling build hook.');
    exit(-1);
  });

  final sigintSub = ProcessSignal.sigint.watch().listen((_) {
    token.cancel(CanceledException('Received SIGINT'));
  }, onError: (_) {});

  final sigtermSub = ProcessSignal.sigterm.watch().listen((_) {
    token.cancel(CanceledException('Received SIGTERM'));
  }, onError: (_) {});

  try {
    await runSquadronBuildHook(args, concurrency: 3);
  } finally {
    sigtermSub.cancel();
    sigintSub.cancel();
  }
}
