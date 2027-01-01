import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'ui.dart';

/// A ball that falls onto the court, bounces, and comes back as another
/// sport. Tap it to throw it up again.
class BallStage extends StatefulWidget {
  const BallStage({
    super.key,
    required this.size,
    this.sports = const ['Basketball', 'Football', 'Padel', 'Volleyball'],
    this.touch = true,
  });
  final double size;
  final List<String> sports;
  final bool touch;

  @override
  State<BallStage> createState() => _BallStageState();
}

class _BallStageState extends State<BallStage>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _ball = GlobalKey<BallState>();

  /// Height above the floor, in ball sizes.
  final _height = ValueNotifier(3.2);
  double _speed = 0;
  double _rest = 0;
  Duration _last = Duration.zero;
  int _sport = 0;
  bool _changing = false;

  static const _gravity = 11.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker.stop();
      _height.value = 0;
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, .04);
    _last = now;
    if (_rest > 0) {
      _rest -= dt;
      if (_rest <= 0) _throw();
      return;
    }
    _speed -= _gravity * dt;
    var h = _height.value + _speed * dt;
    if (h <= 0) {
      h = 0;
      if (_changing) {
        setState(() => _sport = (_sport + 1) % widget.sports.length);
        _changing = false;
      }
      _speed = -_speed * .66;
      _ball.currentState?.push(Offset(1.1 * _speed.abs().clamp(0, 4), 0));
      if (_speed < .9) {
        _speed = 0;
        _rest = 2.4;
      }
    }
    _height.value = h;
  }

  void _throw() {
    _rest = 0;
    _speed = 5.2;
    _changing = true;
    _ball.currentState?.push(const Offset(2.5, 5));
  }

  @override
  void dispose() {
    _ticker.dispose();
    _height.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.size;
    return SizedBox(
      width: d * 1.5,
      height: d * 1.14,
      child: ValueListenableBuilder(
        valueListenable: _height,
        builder: (context, h, child) {
          // Flattens for a moment where it meets the floor.
          final squash = h < .06 && _speed.abs() > 1.2
              ? .045 * (_speed.abs() / 6).clamp(0, 1)
              : 0.0;
          final near = 1 / (1 + h * 1.3);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                bottom: 0,
                child: Container(
                  width: d * (.52 + .3 * (1 - near)),
                  height: d * .09,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(
                      Radius.elliptical(d * .5, d * .05),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.night
                            ? Colors.white.withValues(alpha: .13 * near)
                            : Colors.black.withValues(alpha: .34 * near),
                        blurRadius: d * (.06 + .1 * (1 - near)),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: d * .05 + h * d,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(1 + squash, 1 - squash, 1),
                  child: child,
                ),
              ),
            ],
          );
        },
        child: Ball(
          key: _ball,
          sport: widget.sports[_sport],
          size: d,
          idle: .3,
          touch: widget.touch,
          onTap: widget.touch
              ? () {
                  if (_height.value < 2) _throw();
                }
              : null,
        ),
      ),
    );
  }
}

/// The app's own opening: nothing for a moment, then the ball.
class LaunchLoadingScreen extends StatelessWidget {
  const LaunchLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    // The same ball, in the same place, as the phone's own launch screen.
    body: Center(
      child: Semantics(
        label: tr('Loading'),
        child: const Ball(sport: 'Basketball', size: 92, idle: 3.4),
      ),
    ),
  );
}

/// The first page: the ball, one sentence, and the shortest way in.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final _lines = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lines.value > 0) return;
    MediaQuery.disableAnimationsOf(context)
        ? _lines.value = 1
        : _lines.forward();
  }

  @override
  void dispose() {
    _lines.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          // Scrolls only when a small phone or large text needs it.
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: PlayUpName(size: 24),
                            ),
                          ),
                          LookButton(),
                          LanguageButton(),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 230),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: RepaintBoundary(
                                  child: AnimatedBuilder(
                                    animation: _lines,
                                    builder: (_, _) => CustomPaint(
                                      painter: CourtLines(
                                        AppColors.night
                                            ? const Color(0xFF3A3A3A)
                                            : const Color(0xFFCFCFCF),
                                        progress: _lines.value,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned.fill(
                                child: Align(
                                  alignment: Alignment(0, .62),
                                  child: BallStage(size: 168),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Rise(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Your next game is close.',
                            style: display(
                              37,
                              weight: FontWeight.w800,
                            ).copyWith(height: 1.06),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Rise(
                        index: 1,
                        child: Text(
                          'Find a game at your level, see how far it is, and book the court.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 15.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Rise(
                        index: 2,
                        child: ProviderButtons(
                          first: true,
                          email: () => openPage(context, const AuthScreen()),
                        ),
                      ),
                      Center(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.muted,
                          ),
                          onPressed: () => enterAsGuest(context),
                          child: const Text('Look around first'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Black or white, in one tap.
class LookButton extends StatelessWidget {
  const LookButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr(AppColors.night ? 'Switch to white' : 'Switch to black'),
    onPressed: () {
      HapticFeedback.selectionClick();
      ThemeController.set(AppColors.night ? ThemeMode.light : ThemeMode.dark);
    },
    icon: Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.ink, width: 2),
        gradient: LinearGradient(
          stops: const [.5, .5],
          colors: [AppColors.ink, AppColors.background],
        ),
      ),
    ),
  );
}
