import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/features/settings/presentation/ai_engine_screen.dart';
import 'package:lemontrackai/features/settings/data/openrouter_oauth.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';
import 'package:lemontrackai/features/models/data/model_store.dart';
import 'package:lemontrackai/providers/local_engine_provider.dart';
import 'package:lemontrackai/providers/model_manager_provider.dart';
import 'package:lemontrackai/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLemonEngine implements LemonEngine {
  String? loaded;
  Object? loadError;
  bool _ready = false;

  @override
  bool get isReady => _ready;

  @override
  String? get loadedSource => loaded;

  @override
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress}) async {
    if (loadError != null) throw loadError!;
    loaded = modelSource;
    _ready = true;
  }

  @override
  Stream<String> generate(String prompt) =>
      Stream<String>.fromIterable(const []);

  @override
  void stop() {}

  bool unloaded = false;

  @override
  Future<void> unload() async {
    unloaded = true;
    _ready = false;
  }

  @override
  void dispose() {}
}

class FakeManagerNotifier extends ModelManagerNotifier {
  FakeManagerNotifier(super.ref);

  static List<InstalledModel> items = [];
  static String? deletedPath;

  @override
  Future<void> refresh() async {
    state = AsyncData(List<InstalledModel>.of(items));
  }

  @override
  Future<void> delete(String path) async {
    deletedPath = path;
    items = items.where((m) => m.path != path).toList();
    await refresh();
  }
}

void main() {
  testWidgets('selecting Local (on-device) shows model source and loads',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final fake = FakeLemonEngine();
    FakeManagerNotifier.items = [];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith(
            (ref) async => SharedPreferences.getInstance(),
          ),
          localEngineProvider.overrideWithValue(fake),
          modelManagerProvider.overrideWith(
            (ref) => FakeManagerNotifier(ref),
          ),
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
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, source);

    await tester.tap(find.text('Load model'));
    await tester.pumpAndSettle();
    expect(fake.loaded, source);
    expect(find.text('Model loaded'), findsOneWidget);
  });

  testWidgets('OpenRouter connect flow saves exchanged key', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Uri? launchedUri;
    String? exchangedCode;
    String? exchangedVerifier;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith(
            (ref) async => SharedPreferences.getInstance(),
          ),
          openRouterAuthLauncherProvider.overrideWithValue((uri) async {
            launchedUri = uri;
            return true;
          }),
          openRouterCodeExchangeProvider.overrideWithValue(
            ({required code, required verifier}) async {
              exchangedCode = code;
              exchangedVerifier = verifier;
              return 'sk-or-test';
            },
          ),
        ],
        child: const MaterialApp(home: AiEngineScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySubtype<DropdownButtonFormField<AiProvider>>().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenRouter').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect with OpenRouter'));
    await tester.pumpAndSettle();
    expect(launchedUri?.host, 'openrouter.ai');
    expect(launchedUri?.path, '/auth');

    await tester.enterText(
      find.widgetWithText(TextField, 'Authorization code'),
      'the-code',
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(exchangedCode, 'the-code');
    expect(exchangedVerifier, isNotEmpty);
    final keyField = tester.widget<TextField>(find.byType(TextField).first);
    expect(keyField.controller?.text, 'sk-or-test');
  });

  testWidgets('local section lists installed models and deletes',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    FakeManagerNotifier.items = const [
      InstalledModel(
        name: 'fake-model.gguf',
        path: '/store/fake-model.gguf',
        sizeBytes: 1234,
      ),
    ];
    FakeManagerNotifier.deletedPath = null;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith(
            (ref) async => SharedPreferences.getInstance(),
          ),
          localEngineProvider.overrideWithValue(FakeLemonEngine()),
          modelManagerProvider.overrideWith(
            (ref) => FakeManagerNotifier(ref),
          ),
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

    expect(find.textContaining('fake-model.gguf'), findsWidgets);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Delete model?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(FakeManagerNotifier.deletedPath, '/store/fake-model.gguf');
    expect(find.textContaining('fake-model.gguf'), findsNothing);
  });

  testWidgets('launcher exception shows snackbar instead of crashing',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith(
            (ref) async => SharedPreferences.getInstance(),
          ),
          openRouterAuthLauncherProvider.overrideWithValue(
            (uri) async => throw StateError('no handler'),
          ),
        ],
        child: const MaterialApp(home: AiEngineScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySubtype<DropdownButtonFormField<AiProvider>>().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenRouter').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect with OpenRouter'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not open browser'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed manual load does not persist the typed source',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    FakeManagerNotifier.items = [];
    final fake = FakeLemonEngine()
      ..loadError = const EngineLoadException('boom');
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith(
          (ref) async => SharedPreferences.getInstance(),
        ),
        localEngineProvider.overrideWithValue(fake),
        modelManagerProvider.overrideWith((ref) => FakeManagerNotifier(ref)),
      ],
    );
    addTearDown(container.dispose);
    const defaultSource =
        'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf';
    expect(
      container.read(aiEngineProvider).localModelSource,
      defaultSource,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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

    await tester.enterText(
      find.byType(TextField).first,
      'hf://bogus/nope.gguf',
    );
    await tester.tap(find.text('Load model'));
    await tester.pumpAndSettle();

    expect(find.textContaining('boom'), findsOneWidget);
    expect(
      container.read(aiEngineProvider).localModelSource,
      defaultSource,
    );
  });
}
