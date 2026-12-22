import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/local_engine/lemon_engine.dart';
import '../core/local_engine/llamadart_engine.dart';

/// App-wide singleton on-device engine, disposed with the provider scope.
final localEngineProvider = Provider<LemonEngine>((ref) {
  final engine = LlamaDartEngine();
  ref.onDispose(engine.dispose);
  return engine;
});
