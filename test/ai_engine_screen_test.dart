import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/features/settings/presentation/ai_engine_screen.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';
import 'package:lemontrackai/providers/local_engine_provider.dart';
import 'package:lemontrackai/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLemonEngine implements LemonEngine {
  String? loaded;
  bool _ready = false;

  @override
  bool get isReady => _ready;

  @override
  String? get loadedSource => loaded;

  @override
  Future<void> load(String modelSource) async {
    loaded = modelSource;
    _ready = true;
  }

  @override
  Stream<String> generate(String prompt) =>
      Stream<String>.fromIterable(const []);

  @override
  void stop() {}

  @override
  void dispose() {}
}

void main() {
  testWidgets('selecting Local (on-device) shows model source and loads',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeLemonEngine();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith(
            (ref) async => SharedPreferences.getInstance(),
          ),
          localEngineProvider.overrideWithValue(fake),
        ],
        child: const MaterialApp(home: AiEngineScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySubtype<DropdownButtonFormField<AiProvider>>().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Local (on-device)').last);
    await tester.pumpAndSettle();

    const source =
        'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf';
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, source);

    await tester.tap(find.text('Load model'));
    await tester.pumpAndSettle();
    expect(fake.loaded, source);
    expect(find.text('Model loaded'), findsOneWidget);
  });
}
