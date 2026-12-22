import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:lemontrackai/features/chat/data/chat_repository.dart';
import 'package:lemontrackai/features/chat/domain/chat_thread.dart';
import 'package:lemontrackai/features/chat/domain/message.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HangingChatRepository implements ChatRepository {
  final gate = Completer<void>();
  int sendCount = 0;
  int createCount = 0;

  @override
  Future<List<ChatThread>> getThreads() async => [];

  @override
  Future<ChatThread> createThread({String? title}) async {
    createCount++;
    final now = DateTime.now();
    return ChatThread(
      id: 't1',
      title: title ?? 'New chat',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<List<Message>> getMessages(String threadId) async => [];

  @override
  Future<Message> sendMessage(String threadId, String content) async {
    sendCount++;
    await gate.future;
    return Message(
      id: 'm1',
      threadId: threadId,
      role: MessageRole.assistant,
      content: 'ok',
      timestamp: DateTime.now(),
    );
  }
}

void main() {
  testWidgets('second send while first is in flight is ignored', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repo = HangingChatRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const LemonApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    final input = find.byType(TextField).last;
    await tester.enterText(input, 'first message');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    expect(repo.sendCount, 1);

    // User types and sends again while the first send is still hanging.
    await tester.enterText(input, 'second message');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(repo.createCount, 1);
    expect(repo.sendCount, 1);

    repo.gate.complete();
    await tester.pumpAndSettle();
  });
}
