import 'dart:io';
import 'dart:ui' as ui;

import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/theme/astryx_theme.dart';
import 'package:lemontrackai/shared/widgets/chat_input_bar.dart';

void main() {
  testWidgets('render chat input bar hovered', (tester) async {
    tester.view.physicalSize = const Size(574, 111);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    await tester.pumpWidget(
      AstryxThemeProvider(
        theme: GeminiTheme.theme,
        mode: AstryxColorMode.dark,
        child: MaterialApp(
          theme: GeminiTheme.materialDark(),
          home: Scaffold(
            backgroundColor:
                GeminiTheme.materialDark().scaffoldBackgroundColor,
            body: RepaintBoundary(
              key: key,
              child: ChatInputBar(
                controller: TextEditingController(),
                onSend: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> capture(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(name).writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    await capture('tmp_baseline.png');

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(() => gesture.removePointer());
    await gesture.moveTo(tester.getCenter(find.byType(TextField)));
    await tester.pumpAndSettle();

    await capture('tmp_hover.png');
  });
}
