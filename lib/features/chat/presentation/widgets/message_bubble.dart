import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import '../../domain/message.dart';

/// Gemini-style messages: the assistant replies as plain flowing text,
/// the user's messages sit in a dark rounded bubble on the right.
class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final isUser = message.role == MessageRole.user;
    final bodyStyle = astryx.textStyle(AstryxTypeRole.large).copyWith(
          color: astryx.color(AstryxColorToken.textPrimary),
          height: 1.5,
        );

    if (!isUser) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 10),
                child: Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: astryx.color(AstryxColorToken.textAccent),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SelectableText(
                      message.content,
                      style: bodyStyle,
                    ),
                    if (message.trace.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final line in message.trace)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.build_circle_outlined,
                                size: 12,
                                color: astryx
                                    .color(AstryxColorToken.textSecondary),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  line,
                                  style: astryx
                                      .textStyle(AstryxTypeRole.body)
                                      .copyWith(
                                        fontSize: 12,
                                        color: astryx.color(
                                            AstryxColorToken.textSecondary),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: astryx.color(AstryxColorToken.backgroundMuted),
          borderRadius: BorderRadius.circular(24),
        ),
        child: SelectableText(
          message.content,
          style: bodyStyle,
        ),
      ),
    );
  }
}
