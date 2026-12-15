import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';

/// Gemini-style suggestion cards rendered with Astryx surfaces.
class SuggestionChips extends StatelessWidget {
  const SuggestionChips({super.key, required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final suggestions = AppConstants.suggestionChips.take(3).toList();
    return Column(
      children: [
        for (int i = 0; i < suggestions.length; i++) ...[
          AstryxCard(
            variant: AstryxCardVariant.standard,
            onPressed: () => onTap(suggestions[i]),
            padding: AstryxSpacingToken.spacing4,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    suggestions[i],
                    style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                          color: astryx.color(AstryxColorToken.textPrimary),
                        ),
                  ),
                ),
                Icon(
                  Icons.arrow_outward,
                  size: 16,
                  color: astryx.color(AstryxColorToken.textSecondary),
                ),
              ],
            ),
          ),
          if (i < suggestions.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}
