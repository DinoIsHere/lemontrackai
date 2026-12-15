import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/day_timeline.dart';
import '../../../shared/widgets/week_strip.dart';
import '../domain/time_block.dart';
import 'time_block_controller.dart';
import 'widgets/time_block_editor_sheet.dart';

/// Sunsama-style daily focus goal (4 hours).
const Duration _dailyFocusGoal = Duration(hours: 4);

class TimeBlockScreen extends ConsumerStatefulWidget {
  const TimeBlockScreen({super.key});

  @override
  ConsumerState<TimeBlockScreen> createState() => _TimeBlockScreenState();
}

class _TimeBlockScreenState extends ConsumerState<TimeBlockScreen> {
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(timeBlockControllerProvider.notifier).loadAll();
    });
  }

  void _openEditor({TimeBlock? block, DateTime? slotStart}) {
    final base = slotStart ??
        (block == null
            ? DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day, 13)
            : null);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => TimeBlockEditorSheet(
        block: block,
        initialStart: block == null ? base : null,
        initialEnd: block == null ? base?.add(const Duration(hours: 2)) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final controller = ref.watch(timeBlockControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Time Blocks'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: () => setState(
            () => _selectedDay = _selectedDay.subtract(const Duration(days: 7)),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(
              () => _selectedDay = _selectedDay.add(const Duration(days: 7)),
            ),
          ),
          if (!isSameDay(_selectedDay, DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: () => setState(() => _selectedDay = DateTime.now()),
                child: Text(
                  'Today',
                  style: TextStyle(
                    color: astryx.color(AstryxColorToken.accent),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        child: const Icon(Icons.add),
      ),
      body: controller.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (blocks) {
          final dayBlocks = blocks
              .where((b) => isSameDay(b.start, _selectedDay))
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start));

          return Column(
            children: [
              _FocusStatsHeader(blocks: dayBlocks),
              WeekStrip(
                selectedDay: _selectedDay,
                busyDays: blocks
                    .map((b) => DateTime(b.start.year, b.start.month, b.start.day))
                    .toSet(),
                onSelect: (d) => setState(() => _selectedDay = d),
              ),
              DayTimeline(
                day: _selectedDay,
                items: dayBlocks
                    .map(
                      (b) => DayTimelineItem(
                        id: b.id,
                        title: b.isFocus ? '⚡ ${b.title}' : b.title,
                        start: b.start,
                        end: b.end,
                        color: b.color ?? Colors.deepPurple,
                        accent: b.isFocus,
                        subtitle: b.isFocus ? 'Focus' : b.description,
                      ),
                    )
                    .toList(),
                onItemTap: (item) => _openEditor(
                  block: blocks.where((b) => b.id == item.id).firstOrNull,
                ),
                onSlotTap: (slotStart) => _openEditor(slotStart: slotStart),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Focus minutes today + progress toward the daily goal.
class _FocusStatsHeader extends StatelessWidget {
  const _FocusStatsHeader({required this.blocks});

  final List<TimeBlock> blocks;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final accent = astryx.color(AstryxColorToken.accent);

    final focusMinutes = blocks
        .where((b) => b.isFocus)
        .fold<Duration>(Duration.zero, (sum, b) {
      final d = b.end.difference(b.start);
      return d.isNegative ? sum : sum + d;
    });

    final goalMinutes = _dailyFocusGoal.inMinutes;
    final progress = goalMinutes == 0 ? 0.0 : (focusMinutes.inMinutes / goalMinutes).clamp(0.0, 1.0);
    final hours = focusMinutes.inHours;
    final minutes = focusMinutes.inMinutes.remainder(60);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(
                hours > 0 ? '$hours h $minutes min focused' : '$minutes min focused',
                style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                  fontWeight: FontWeight.w600,
                  color: astryx.color(AstryxColorToken.textPrimary),
                ),
              ),
              const Spacer(),
              Text(
                'of ${_dailyFocusGoal.inHours}h goal',
                style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                  fontSize: 12,
                  color: astryx.color(AstryxColorToken.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor:
                    astryx.color(AstryxColorToken.backgroundMuted),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

