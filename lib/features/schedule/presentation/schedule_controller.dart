import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../providers/repository_providers.dart';
import '../../assignments/data/assignment_link_service.dart';
import '../../assignments/presentation/assignment_controller.dart';
import '../../kanban/presentation/kanban_controller.dart';
import '../data/schedule_repository.dart';
import '../domain/schedule_event.dart';

final scheduleControllerProvider =
    StateNotifierProvider<ScheduleController, AsyncValue<List<ScheduleEvent>>>((ref) {
  return ScheduleController(
    ref,
    ref.watch(scheduleRepositoryProvider),
    ref.watch(assignmentLinkServiceProvider),
  );
});

class ScheduleController extends StateNotifier<AsyncValue<List<ScheduleEvent>>> {
  ScheduleController(this._ref, this._repo, this._links)
      : super(const AsyncValue.loading()) {
    loadAll();
  }

  final Ref _ref;
  final ScheduleRepository _repo;
  final AssignmentLinkService _links;
  final _uuid = const Uuid();

  Future<void> loadAll() async {
    state = const AsyncValue.loading();
    try {
      final events = await _repo.getAllEvents();
      if (!mounted) return;
      state = AsyncValue.data(events);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadForDay(DateTime day) async {
    state = const AsyncValue.loading();
    try {
      final events = await _repo.getEventsForDay(day);
      if (!mounted) return;
      state = AsyncValue.data(events);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadForRange(DateTime start, DateTime end) async {
    state = const AsyncValue.loading();
    try {
      final events = await _repo.getEventsForRange(start, end);
      if (!mounted) return;
      state = AsyncValue.data(events);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<ScheduleEvent> createEvent({
    required String title,
    required DateTime start,
    required DateTime end,
    required ScheduleCategory category,
    String? description,
    String? id,
  }) async {
    final event = ScheduleEvent(
      id: id ?? _uuid.v4(),
      title: title,
      start: start,
      end: end,
      category: category,
      description: description,
    );
    final created = await _repo.createEvent(event);
    await loadAll();
    return created;
  }

  Future<ScheduleEvent> updateEvent(ScheduleEvent event) async {
    final updated = await _repo.updateEvent(event);
    final affected = await _links.applyEventChange(updated);
    if (affected != null) {
      _ref.invalidate(assignmentControllerProvider);
      _ref.invalidate(kanbanControllerProvider);
    }
    await loadAll();
    return updated;
  }

  Future<void> deleteEvent(String id) async {
    await _repo.deleteEvent(id);
    final affected = await _links.applyEventDeleted(id);
    if (affected != null) {
      _ref.invalidate(assignmentControllerProvider);
    }
    await loadAll();
  }
}
