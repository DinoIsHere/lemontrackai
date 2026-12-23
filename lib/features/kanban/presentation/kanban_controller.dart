import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../providers/repository_providers.dart';
import '../../assignments/data/assignment_link_service.dart';
import '../../assignments/presentation/assignment_controller.dart';
import '../data/kanban_repository.dart';
import '../domain/kanban_card.dart';

final kanbanControllerProvider =
    StateNotifierProvider<KanbanController, AsyncValue<List<KanbanCard>>>((ref) {
  return KanbanController(
    ref,
    ref.watch(kanbanRepositoryProvider),
    ref.watch(assignmentLinkServiceProvider),
  );
});

class KanbanController extends StateNotifier<AsyncValue<List<KanbanCard>>> {
  KanbanController(this._ref, this._repo, this._links)
      : super(const AsyncValue.loading()) {
    loadAll();
  }

  final Ref _ref;
  final KanbanRepository _repo;
  final AssignmentLinkService _links;
  final _uuid = const Uuid();

  Future<void> loadAll() async {
    if (!mounted) return;
    state = const AsyncValue.loading();
    try {
      final cards = await _repo.getAllCards();
      if (!mounted) return;
      state = AsyncValue.data(cards);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<KanbanCard> createCard({
    required String title,
    String? description,
    KanbanStatus status = KanbanStatus.todo,
    int order = 0,
    DateTime? dueDate,
    String? id,
  }) async {
    final card = KanbanCard(
      id: id ?? _uuid.v4(),
      title: title,
      description: description,
      status: status,
      order: order,
      dueDate: dueDate,
    );
    final created = await _repo.createCard(card);
    await loadAll();
    return created;
  }

  Future<KanbanCard> updateCard(KanbanCard card) async {
    final updated = await _repo.updateCard(card);
    await _applyAssignmentLink(updated);
    await loadAll();
    return updated;
  }

  Future<void> deleteCard(String id) async {
    await _repo.deleteCard(id);
    final affected = await _links.applyKanbanCardDeleted(id);
    if (affected != null) {
      _ref.invalidate(assignmentControllerProvider);
    }
    await loadAll();
  }

  Future<void> moveCard(String id, KanbanStatus status, int order) async {
    await _repo.moveCard(id, status, order);
    final cards = await _repo.getAllCards();
    for (final c in cards) {
      if (c.id == id) {
        await _applyAssignmentLink(c);
        break;
      }
    }
    await loadAll();
  }

  Future<void> _applyAssignmentLink(KanbanCard card) async {
    final affected = await _links.applyKanbanCardChange(card);
    if (affected != null) {
      _ref.invalidate(assignmentControllerProvider);
    }
  }
}
