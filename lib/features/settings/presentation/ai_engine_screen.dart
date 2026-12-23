import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/ai_engine_provider.dart';
import 'ai_engine/connections_section.dart';
import 'ai_engine/local_model_section.dart';

/// AI Engine settings: BYOK connections (top) and, when the local provider
/// is selected, on-device model store/manager/settings below.
class AiEngineScreen extends ConsumerWidget {
  const AiEngineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLocal = ref.watch(
      aiEngineProvider.select((c) => c.provider == AiProvider.local),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Engine'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const ConnectionsSection(),
          // State (fetch/load in flight, typed text, status) survives
          // provider switches instead of remounting mid-operation.
          Visibility(
            visible: isLocal,
            maintainState: true,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 16),
                LocalModelSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
