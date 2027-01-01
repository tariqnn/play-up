// Draws the app icon from the same mark and the same ball the app uses:
//   flutter test tool/icon_test.dart && dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playup/ball.dart';

void main() {
  testWidgets('app icon', (tester) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset('shaders/ball.frag');
      Future<void> draw(String name, double mark, {required bool back}) async {
        const size = 1024.0;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        if (back) {
          canvas.drawRect(
            const Rect.fromLTWH(0, 0, size, size),
            Paint()..color = Colors.black,
          );
        }
        final s = size * mark;
        // The stem and the ball together sit in the middle.
        canvas.translate((size - s) / 2 - s * .02, (size - s) / 2);
        final centre = Offset(s * .56, s * .37);
        canvas.drawPath(
          Path.combine(
            PathOperation.union,
            Path()
              ..addRect(Rect.fromLTRB(s * .15, s * .04, s * .36, s * .97))
              ..addRect(Rect.fromLTRB(s * .15, s * .04, centre.dx, s * .70)),
            Path()..addOval(Rect.fromCircle(center: centre, radius: s * .33)),
          ),
          Paint()..color = Colors.white,
        );
        final d = (s * .46).roundToDouble();
        final shader = program.fragmentShader();
        final turn = [-.18, .36, .12, .9];
        final values = [d, d, ...turn, 0.0, 0.0];
        for (final (i, value) in values.indexed) {
          shader.setFloat(i, value);
        }
        final ballRecorder = ui.PictureRecorder();
        Canvas(
          ballRecorder,
        ).drawRect(Rect.fromLTWH(0, 0, d, d), Paint()..shader = shader);
        final ball = await ballRecorder.endRecording().toImage(
          d.toInt(),
          d.toInt(),
        );
        canvas.drawImage(ball, centre - Offset(d / 2, d / 2), Paint());
        final image = await recorder.endRecording().toImage(1024, 1024);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          'assets/icon/$name.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      }

      // The ball on the phone's launch screen, turned the way the app starts it.
      Future<void> launch(String path, int canvasSize, double d) async {
        final shader = program.fragmentShader();
        final q = Spin.start;
        final values = [d, d, q.x, q.y, q.z, q.w, 0.0, 0.0];
        for (final (i, value) in values.indexed) {
          shader.setFloat(i, value);
        }
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.translate((canvasSize - d) / 2, (canvasSize - d) / 2);
        canvas.drawRect(Rect.fromLTWH(0, 0, d, d), Paint()..shader = shader);
        final image = await recorder.endRecording().toImage(
          canvasSize,
          canvasSize,
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(path)
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes!.buffer.asUint8List());
      }

      const android = 'android/app/src/main/res/drawable-nodpi';
      await launch('$android/launch_ball.png', 276, 276);
      await launch('$android/launch_splash.png', 864, 276);
      const ios = 'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage';
      for (final (name, scale) in [('', 1), ('@2x', 2), ('@3x', 3)]) {
        await launch('$ios$name.png', 92 * scale, 92.0 * scale);
      }

      await draw('mark_icon', .74, back: true);
      await draw('mark_foreground', .52, back: false);
    });
  });
}
