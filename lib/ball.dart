import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'kit.dart';
import 'ui.dart';

/// Which ball a sport is played with, in the order the shader knows them.
int ballOf(String sport) {
  final name = sport.toLowerCase();
  if (name.contains('basket') || name.contains('3x3')) return 0;
  if (name.contains('foot') || name.contains('soccer')) return 1;
  if (name.contains('padel') ||
      name.contains('tennis') ||
      name.contains('badminton')) {
    return 2;
  }
  if (name.contains('volley') || name.contains('dodge')) return 3;
  if (name.contains('run')) return 4;
  if (name.contains('cycl') || name.contains('bik')) return 5;
  return 0;
}

/// A rotation that can be added to without ever locking up.
@immutable
class Spin {
  const Spin(this.x, this.y, this.z, this.w);
  static const start = Spin(.28, -.36, .1, .884);
  final double x, y, z, w;

  /// Turns by [dx] and [dy] radians the way a finger would roll the ball.
  Spin roll(double dx, double dy, [double dz = 0]) {
    final angle = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (angle < 1e-6) return this;
    final s = math.sin(angle / 2) / angle;
    return Spin(-dy * s, -dx * s, dz * s, math.cos(angle / 2)) * this;
  }

  Spin operator *(Spin o) {
    // The new turn happens in front of the viewer, before the old one.
    final a = o, b = this;
    final nx = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y;
    final ny = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x;
    final nz = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w;
    final nw = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z;
    final length = math.sqrt(nx * nx + ny * ny + nz * nz + nw * nw);
    return Spin(nx / length, ny / length, nz / length, nw / length);
  }
}

/// Loads the ball once; until then, and on phones that cannot run it, a drawn
/// ball is shown instead.
class BallArt {
  static final program = ValueNotifier<ui.FragmentProgram?>(null);

  static Future<void> load() async {
    try {
      program.value = await ui.FragmentProgram.fromAsset('shaders/ball.frag');
    } catch (error) {
      debugPrint('The ball is drawn flat on this device: $error');
    }
  }
}

/// The ball itself, standing still or turning slowly, that a finger can spin.
class Ball extends StatefulWidget {
  const Ball({
    super.key,
    required this.sport,
    required this.size,
    this.idle = .35,
    this.touch = false,
    this.grey = false,
    this.onTap,
  });
  final String sport;
  final double size;

  /// How fast it turns by itself, in radians a second.
  final double idle;
  final bool touch;
  final bool grey;
  final VoidCallback? onTap;

  @override
  State<Ball> createState() => BallState();
}

class BallState extends State<Ball> with SingleTickerProviderStateMixin {
  final _spin = ValueNotifier(Spin.start);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Offset _speed = Offset.zero;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wake();
  }

  @override
  void didUpdateWidget(Ball oldWidget) {
    super.didUpdateWidget(oldWidget);
    _wake();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  void _wake() {
    if (_still) {
      _ticker.stop();
    } else if (!_ticker.isActive &&
        (widget.idle != 0 || _speed.distance > .02)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// Gives the ball a push, in radians a second.
  void push(Offset speed) {
    _speed += speed;
    _wake();
  }

  void _tick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, .05);
    _last = now;
    if (_held) return;
    _speed *= math.pow(.22, dt).toDouble();
    final calm = _speed.distance < .02;
    if (calm && widget.idle == 0) return _ticker.stop();
    _spin.value = _spin.value.roll(
      (_speed.dx + widget.idle) * dt,
      (_speed.dy + widget.idle * .22) * dt,
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ball = RepaintBoundary(
      child: ValueListenableBuilder(
        valueListenable: BallArt.program,
        builder: (context, program, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: program == null
              ? FlatBall(widget.sport)
              : _BallPainter(
                  program.fragmentShader(),
                  _spin,
                  ballOf(widget.sport),
                  widget.grey,
                ),
        ),
      ),
    );
    if (!widget.touch && widget.onTap == null) {
      return ExcludeSemantics(child: ball);
    }
    return GestureDetector(
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            },
      onPanStart: widget.touch ? (_) => _held = true : null,
      onPanUpdate: widget.touch
          ? (drag) => _spin.value = _spin.value.roll(
              drag.delta.dx / widget.size * 2,
              drag.delta.dy / widget.size * 2,
            )
          : null,
      onPanCancel: widget.touch ? () => _held = false : null,
      onPanEnd: widget.touch
          ? (drag) {
              _held = false;
              _speed = Offset.zero;
              push(drag.velocity.pixelsPerSecond / widget.size * 1.6);
            }
          : null,
      child: ExcludeSemantics(child: ball),
    );
  }
}

class _BallPainter extends CustomPainter {
  _BallPainter(this.shader, this.spin, this.sport, this.grey)
    : super(repaint: spin);
  final ui.FragmentShader shader;
  final ValueListenable<Spin> spin;
  final int sport;
  final bool grey;

  @override
  void paint(Canvas canvas, Size size) {
    final turn = spin.value;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, turn.x)
      ..setFloat(3, turn.y)
      ..setFloat(4, turn.z)
      ..setFloat(5, turn.w)
      ..setFloat(6, sport.toDouble())
      ..setFloat(7, grey ? 1 : 0);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_BallPainter old) =>
      old.sport != sport || old.grey != grey || old.shader != shader;
}

/// A small drawn ball for lists and maps, where a live one would be wasteful.
class FlatBall extends CustomPainter {
  const FlatBall(this.sport);
  final String sport;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final circle = Rect.fromCircle(center: c, radius: r);
    final kind = ballOf(sport);
    final tint = ballTint(sport);
    canvas
      ..save()
      ..clipPath(Path()..addOval(circle))
      ..drawRect(
        circle,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.4, -.5),
            radius: 1.15,
            colors: [
              Color.lerp(tint, Colors.white, .3)!,
              tint,
              Color.lerp(tint, Colors.black, kind == 1 ? .34 : .62)!,
            ],
            stops: const [0, .45, 1],
          ).createShader(circle),
      );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, r * .085)
      ..color = kind == 2 || kind == 4 ? Colors.white : const Color(0xE6101010);
    Rect at(double dx, double dy, double k) =>
        Rect.fromCircle(center: c + Offset(dx * r, dy * r), radius: k * r);
    switch (kind) {
      case 0:
        canvas
          ..drawLine(c - Offset(r, r * .3), c + Offset(r, r * .3), line)
          ..drawLine(c - Offset(-r * .3, r), c + Offset(-r * .3, r), line)
          ..drawOval(at(-1.18, -.3, .92), line)
          ..drawOval(at(1.18, .3, .92), line);
      case 1:
        final dark = Paint()..color = const Color(0xFF111111);
        Path five(Offset o, double k, double turn) => Path()
          ..addPolygon([
            for (var i = 0; i < 5; i++)
              c +
                  o * r +
                  Offset.fromDirection(turn + i * math.pi * 2 / 5, k * r),
          ], true);
        canvas.drawPath(five(Offset.zero, .34, -math.pi / 2), dark);
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * math.pi * 2 / 5;
          canvas
            ..drawLine(
              c + Offset.fromDirection(a, r * .34),
              c + Offset.fromDirection(a, r * .72),
              line,
            )
            ..drawPath(
              five(Offset.fromDirection(a, .99), .27, a + math.pi),
              dark,
            );
        }
      case 2:
        canvas
          ..drawOval(at(-1.05, -.35, .85), line)
          ..drawOval(at(1.05, .35, .85), line);
      case 3:
        final blue = Paint()..color = const Color(0xFF1E49B8);
        canvas.drawOval(at(.95, .6, .95), blue);
        for (final k in [.95, 1.4]) {
          canvas
            ..drawOval(at(.95, .6, k), line)
            ..drawOval(at(-1.25, -.5, k - .15), line);
        }
      default:
        for (final k in [-.5, 0.0, .5]) {
          canvas.drawLine(
            c + Offset(-r, k * r + r * .25),
            c + Offset(r, k * r - r * .25),
            line,
          );
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlatBall old) => old.sport != sport;
}

Color ballTint(String sport) => switch (ballOf(sport)) {
  0 => const Color(0xFFE8641B),
  1 => const Color(0xFFF2F2F2),
  2 => const Color(0xFFCDEB2D),
  3 => const Color(0xFFF7C71E),
  4 => const Color(0xFFD5402B),
  _ => const Color(0xFF17A8A2),
};

/// The drawn ball as a widget.
class BallDot extends StatelessWidget {
  const BallDot({super.key, required this.sport, this.size = 24});
  final String sport;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = sport.toLowerCase();
    final round =
        ballOf(sport) != 0 && ballOf(sport) < 4 ||
        name.contains('basket') ||
        name.contains('3x3');
    return ExcludeSemantics(
      child: round
          ? CustomPaint(size: Size.square(size), painter: FlatBall(sport))
          : Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ballOf(sport) >= 4
                    ? ballTint(sport)
                    : const Color(0xFF5A5A5A),
              ),
              child: Icon(
                sportIcon(sport),
                color: Colors.white,
                size: size * .66,
              ),
            ),
    );
  }
}

/// Turns while something loads.
class BallLoader extends StatelessWidget {
  const BallLoader({super.key, this.size = 44, this.sport = 'Basketball'});
  final double size;
  final String sport;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tr('Loading'),
    child: Ball(sport: sport, size: size, idle: 5),
  );
}
