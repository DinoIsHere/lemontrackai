import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/kanban_card.dart';
import 'kanban_controller.dart';
import 'widgets/kanban_card_editor_sheet.dart';

/// Column width for the horizontally scrolling Trello-style board.
const double _columnWidth = 280.0;

class KanbanBoardScreen extends ConsumerStatefulWidget {
  const KanbanBoardScreen({super.key});

  @override
  ConsumerState<KanbanBoardScreen> createState() => _KanbanBoardScreenState();
}

class _KanbanBoardScreenState extends ConsumerState<KanbanBoardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(kanbanControllerProvider.notifier).loadAll();
    });
  }

  void _openEditor({KanbanCard? card, KanbanStatus? initialStatus}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          KanbanCardEditorSheet(card: card, initialStatus: initialStatus),
    );
  }

  Future<void> _moveCard(KanbanCard card, KanbanStatus status) async {
    if (card.status == status) return; // drop into same column = no-op
    await ref
        .read(kanbanControllerProvider.notifier)
        .moveCard(card.id, status, 0);
  }

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final controller = ref.watch(kanbanControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kanban'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        child: const Icon(Icons.add),
      ),
      body: controller.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (cards) {
          Widget buildColumn(
            String title,
            List<KanbanCard> list,
            KanbanStatus status,
          ) {
            return SizedBox(
              width: _columnWidth,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: DragTarget<KanbanCard>(
                  onWillAcceptWithDetails: (details) =>
                      details.data.status != status,
                  onAcceptWithDetails: (details) {
                    _moveCard(details.data, status);
                    HapticFeedback.mediumImpact();
                  },
                  builder: (context, candidate, _) {
                    final highlighted = candidate.isNotEmpty;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: astryx.color(AstryxColorToken.backgroundSurface),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: highlighted || candidate.isNotEmpty
                              ? astryx.color(AstryxColorToken.accent)
                              : astryx
                                    .color(AstryxColorToken.border)
                                    .withValues(alpha: 0.4),
                          width: highlighted || candidate.isNotEmpty ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
                            child: Row(
                              children: [
                                Text(
                                  title,
                                  style: astryx
                                      .headingStyle(5)
                                      .copyWith(
                                        color: astryx.color(
                                          AstryxColorToken.textPrimary,
                                        ),
                                      ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${list.length}',
                                  style: astryx
                                      .textStyle(AstryxTypeRole.body)
                                      .copyWith(
                                        color: astryx.color(
                                          AstryxColorToken.textSecondary,
                                        ),
                                      ),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(Icons.add, size: 20),
                                  color: astryx.color(
                                    AstryxColorToken.textSecondary,
                                  ),
                                  onPressed: () =>
                                      _openEditor(initialStatus: status),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.builder(
                              padding: const EdgeInsets.all(8),
                              itemCount: list.length,
                              itemBuilder: (context, i) {
                                final card = list[i];
                                return LongPressDraggable<KanbanCard>(
                                  data: card,
                                  onDragStarted: HapticFeedback.mediumImpact,
                                  feedback: Material(
                                    color: Colors.transparent,
                                    child: SizedBox(
                                      width: _columnWidth - 40,
                                      child: _CardTile(
                                        card: card,
                                        dragging: true,
                                      ),
                                    ),
                                  ),
                                  childWhenDragging: Opacity(
                                    opacity: 0.4,
                                    child: _CardTile(card: card),
                                  ),
                                  child: _CardTile(
                                    card: card,
                                    onTap: () => _openEditor(card: card),
                                    onMoveTo: (s) => _moveCard(card, s),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            );
          }

          // Trello board: columns fill the body height; horizontal scroll only.
          return LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                height: constraints.maxHeight,
                width: _columnWidth * 3 + 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildColumn(
                      'To do',
                      cards.where((c) => c.status == KanbanStatus.todo).toList()
                        ..sort((a, b) => a.order.compareTo(b.order)),
                      KanbanStatus.todo,
                    ),
                    buildColumn(
                      'In progress',
                      cards
                          .where((c) => c.status == KanbanStatus.inProgress)
                          .toList()
                        ..sort((a, b) => a.order.compareTo(b.order)),
                      KanbanStatus.inProgress,
                    ),
                    buildColumn(
                      'Done',
                      cards.where((c) => c.status == KanbanStatus.done).toList()
                        ..sort((a, b) => a.order.compareTo(b.order)),
                      KanbanStatus.done,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CardTile extends ConsumerWidget {
  const _CardTile({
    required this.card,
    this.onTap,
    this.onMoveTo,
    this.dragging = false,
  });

  final KanbanCard card;
  final VoidCallback? onTap;
  final ValueChanged<KanbanStatus>? onMoveTo;
  final bool dragging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final astryx = AstryxTheme.of(context);
    final done = card.status == KanbanStatus.done;

    // Priority chip: due-date driven, compared on day boundaries so a
    // due date with a time doesn't read "Soon" for its first 24 overdue hours.
    Color? chipColor;
    String? chipLabel;
    if (card.dueDate != null && !done) {
      final now = DateTime.now();
      final dueDay = DateTime(card.dueDate!.year, card.dueDate!.month, card.dueDate!.day);
      final today = DateTime(now.year, now.month, now.day);
      final days = dueDay.difference(today).inDays;
      if (days < 0) {
        chipColor = const Color(0xFFf28b82);
        chipLabel = 'Overdue';
      } else if (days <= 3) {
        chipColor = const Color(0xFFfdd663);
        chipLabel = 'Soon';
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Stack(
        children: [
          AstryxCard(
            variant: AstryxCardVariant.standard,
            onPressed: onTap,
            padding: AstryxSpacingToken.spacing4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.title,
                  style: astryx
                      .textStyle(AstryxTypeRole.body)
                      .copyWith(
                        fontWeight: FontWeight.w600,
                        color: astryx.color(AstryxColorToken.textPrimary),
                        decoration: done ? TextDecoration.lineThrough : null,
                        decorationColor: astryx.color(
                          AstryxColorToken.textSecondary,
                        ),
                      ),
                ),
                if (card.description != null && card.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      card.description!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: astryx
                          .textStyle(AstryxTypeRole.body)
                          .copyWith(
                            fontSize: 12,
                            color: astryx.color(AstryxColorToken.textSecondary),
                          ),
                    ),
                  ),
                if (chipLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: chipColor!.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        chipLabel,
                        style: astryx
                            .textStyle(AstryxTypeRole.body)
                            .copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF202124),
                            ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Popup menu fallback (Trello keeps a card menu too).
          if (onMoveTo != null)
            Positioned(
              top: 0,
              right: 0,
              child: PopupMenuButton<KanbanStatus>(
                onSelected: onMoveTo!,
                iconColor: astryx.color(AstryxColorToken.textSecondary),
                padding: EdgeInsets.zero,
                itemBuilder: (context) => [
                  if (card.status != KanbanStatus.todo)
                    const PopupMenuItem(
                      value: KanbanStatus.todo,
                      child: Text('Move to To do'),
                    ),
                  if (card.status != KanbanStatus.inProgress)
                    const PopupMenuItem(
                      value: KanbanStatus.inProgress,
                      child: Text('Move to In progress'),
                    ),
                  if (card.status != KanbanStatus.done)
                    const PopupMenuItem(
                      value: KanbanStatus.done,
                      child: Text('Move to Done'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
