import 'package:cancelation_token/cancelation_token.dart';

import 'squadron_error.dart';

abstract class TaskException implements SquadronError, CanceledException {}
