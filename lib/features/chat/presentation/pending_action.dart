import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ai_actions/ai_action.dart';

/// A destructive action awaiting the user's Confirm/Cancel in the chat UI.
class PendingAiAction {
  final String threadId;
  final AiAction action;
  final String summary;

  const PendingAiAction({
    required this.threadId,
    required this.action,
    required this.summary,
  });
}

/// Bridges the tool loop's confirmation gate with the chat screen.
/// [request] is the gate side (stores the action, waits for the user);
/// [resolve] is the UI side (Confirm/Cancel buttons).
class PendingAiActionController extends StateNotifier<PendingAiAction?> {
  PendingAiActionController() : super(null);

  Completer<bool>? _completer;

  Future<bool> request(PendingAiAction action) {
    // Supersede any prior pending action as declined.
    _completer?.complete(false);
    _completer = Completer<bool>();
    state = action;
    return _completer!.future;
  }

  void resolve(bool confirmed) {
    _completer?.complete(confirmed);
    _completer = null;
    state = null;
  }
}

final pendingAiActionProvider =
    StateNotifierProvider<PendingAiActionController, PendingAiAction?>(
        (ref) => PendingAiActionController());
