import 'package:uuid/uuid.dart';

import '../../kanban/domain/kanban_card.dart';
import 'args.dart';
import 'assistant_tool.dart';

class CreateCardTool extends AssistantTool {
  const CreateCardTool();

  @override
  String get name => 'create_card';

  @override
  String get description => 'Create a kanban card.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'status': {
            'type': 'string',
            'enum': ['todo', 'inProgress', 'done'],
          },
          'due_date': {'type': 'string', 'description': 'ISO-8601 date'},
          'description': {'type': 'string'},
        },
        'required': ['title'],
      };

  @override
  bool get mutatesData => true;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final title = requireString(args, 'title');
      final status = enumByName(
        KanbanStatus.values,
        optionalString(args, 'status'),
        KanbanStatus.todo,
      );
      final cards = await context.kanban.getAllCards();
      final maxOrder = cards
          .where((c) => c.status == status)
          .fold<int>(-1, (max, c) => c.order > max ? c.order : max);
      final card = KanbanCard(
        id: const Uuid().v4(),
        title: title,
        description: optionalString(args, 'description'),
        status: status,
        order: maxOrder + 1,
        dueDate: optionalDate(args, 'due_date'),
      );
      final created = await context.kanban.createCard(card);
      return ToolResult.success(
        "Created card '${created.title}' in ${created.status.name}",
        {
          'id': created.id,
          'title': created.title,
          'status': created.status.name,
          'order': created.order,
        },
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}

class UpdateCardTool extends AssistantTool {
  const UpdateCardTool();

  @override
  String get name => 'update_card';

  @override
  String get description => 'Change an existing kanban card by id.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
          'title': {'type': 'string'},
          'status': {
            'type': 'string',
            'enum': ['todo', 'inProgress', 'done'],
          },
          'due_date': {'type': 'string', 'description': 'ISO-8601 date'},
          'description': {'type': 'string'},
        },
        'required': ['id'],
      };

  @override
  bool get mutatesData => true;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final id = requireString(args, 'id');
      final cards = await context.kanban.getAllCards();
      final existing = cards.where((c) => c.id == id).firstOrNull;
      if (existing == null) return ToolResult.failure('No card with id "$id"');

      final status = optionalString(args, 'status');
      final updated = existing.copyWith(
        title: optionalString(args, 'title') ?? existing.title,
        status: status == null
            ? existing.status
            : enumByName(KanbanStatus.values, status, existing.status),
        dueDate: optionalDate(args, 'due_date') ?? existing.dueDate,
        description: optionalString(args, 'description') ?? existing.description,
      );
      await context.kanban.updateCard(updated);
      return ToolResult.success(
        "Updated card '${updated.title}' (${updated.status.name})",
        {'id': updated.id, 'title': updated.title, 'status': updated.status.name},
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}

class LinkCardToBlockTool extends AssistantTool {
  const LinkCardToBlockTool();

  @override
  String get name => 'link_card_to_block';

  @override
  String get description =>
      'Link a kanban card to a time block so both screens agree.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'card_id': {'type': 'string'},
          'block_id': {'type': 'string'},
        },
        'required': ['card_id', 'block_id'],
      };

  @override
  bool get mutatesData => true;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final cardId = requireString(args, 'card_id');
      final blockId = requireString(args, 'block_id');

      final cards = await context.kanban.getAllCards();
      final card = cards.where((c) => c.id == cardId).firstOrNull;
      if (card == null) return ToolResult.failure('No card with id "$cardId"');

      final blocks = await context.timeBlocks.getAllBlocks();
      final block = blocks.where((b) => b.id == blockId).firstOrNull;
      if (block == null) {
        return ToolResult.failure('No time block with id "$blockId"');
      }

      await context.kanban
          .updateCard(card.copyWith(linkedTimeBlockId: blockId));
      await context.timeBlocks
          .updateBlock(block.copyWith(linkedTaskId: cardId));

      return ToolResult.success(
        "Linked card '${card.title}' to block '${block.title}'",
        {'card_id': cardId, 'block_id': blockId},
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}
