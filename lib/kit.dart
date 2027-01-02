import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';

import 'location_service.dart';
import 'main.dart';
import 'ui.dart';

/// PlayUp's shared building blocks.

IconData sportIcon(String sport) => switch (sport.toLowerCase()) {
  'basketball' || '3x3 basketball' => Icons.sports_basketball_rounded,
  'football' => Icons.sports_soccer_rounded,
  'padel' || 'tennis' || 'badminton' => Icons.sports_tennis_rounded,
  'volleyball' => Icons.sports_volleyball_rounded,
  'running' => Icons.directions_run_rounded,
  'cycling' => Icons.directions_bike_rounded,
  'dodgeball' => Icons.sports_handball_rounded,
  'fitness' => Icons.fitness_center_rounded,
  _ => Icons.sports_rounded,
};

/// The colour of the sport's ball, for the few marks that are not the ball.
Color sportColor(String sport) => ballTint(sport);

/// Comes up into place when a page or a list first appears.
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.index = 0, this.by = 26});
  final Widget child;
  final int index;
  final double by;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 520 + widget.index.clamp(0, 8) * 55),
  );
  late final _curve = CurvedAnimation(
    parent: _move,
    curve: Interval(
      widget.index.clamp(0, 8) * 55 / (520 + widget.index.clamp(0, 8) * 55),
      1,
      curve: Curves.easeOutCubic,
    ),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _move.value = 1 : _move.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: AnimatedBuilder(
      animation: _curve,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, (1 - _curve.value) * widget.by),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

/// Gives way a little under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool down) {
    if (_down != down && (widget.enabled || !down)) {
      setState(() => _down = down);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !MediaQuery.disableAnimationsOf(context) ? .975 : 1,
      duration: Duration(milliseconds: _down ? 90 : 260),
      curve: _down ? Curves.easeOut : Curves.easeOutBack,
      child: widget.child,
    ),
  );
}

/// Builds again whenever my place changes, so no distance is ever old.
class WithPlace extends StatelessWidget {
  const WithPlace({super.key, required this.builder});
  final Widget Function(BuildContext context, AppLocation? place) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: LocationService.instance.current,
    builder: (context, place, _) => builder(context, place),
  );
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

void showNote(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// Turns any error into a sentence a player can act on.
String plainError(Object error) => error
    .toString()
    .replaceFirst(RegExp(r'^(DomainValidationException|Bad state): '), '')
    .replaceFirst(RegExp(r'^\[[^\]]+\] '), '');

class AppScrollPage extends StatelessWidget {
  const AppScrollPage({super.key, required this.child, this.topPadding = 12});
  final Widget child;
  final double topPadding;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: topPadding > 0,
    bottom: false,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final gutter = constraints.maxWidth > 800
            ? (constraints.maxWidth - 760) / 2
            : 18.0;
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            gutter,
            topPadding,
            gutter,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [child],
        );
      },
    ),
  );
}

class PageTopBar extends StatelessWidget {
  const PageTopBar({super.key, required this.title, this.onBack, this.action});
  final String title;
  final VoidCallback? onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 52),
    child: Row(
      children: [
        if (onBack != null) ...[
          IconButton(
            tooltip: tr('Back'),
            onPressed: onBack,
            style: IconButton.styleFrom(backgroundColor: AppColors.raised),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: display(
                onBack == null ? 32 : 19,
                weight: onBack == null ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
    this.action = 'See all',
  });
  final String title;
  final VoidCallback? onSeeAll;
  final String action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: display(17.5)),
        ),
      ),
      if (onSeeAll != null)
        TextButton(onPressed: onSeeAll, child: Text(action)),
    ],
  );
}

/// A court: a flat rectangle for things that belong together.
class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = courtRadius,
    this.color,
    this.borderColor,
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    enabled: onTap != null,
    child: Material(
      color: color ?? AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: borderColor ?? AppColors.line,
          width: borderColor == null || borderColor == AppColors.line ? 1 : 1.6,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          child: Padding(padding: padding, child: child),
        ),
      ),
    ),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.go = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  /// White on a panel that is always black.
  final bool go;

  @override
  Widget build(BuildContext context) => Press(
    enabled: onPressed != null && !busy,
    child: FilledButton(
      style: go
          ? FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              minimumSize: const Size(double.infinity, 54),
            )
          : FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 54),
            ),
      onPressed: onPressed == null || busy
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!();
            },
      child: busy
          ? const SizedBox.square(dimension: 20, child: BallLoader(size: 22))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    ),
  );
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Press(
    enabled: onPressed != null,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 54),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 8)],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    ),
  );
}

/// A choice in a row of choices: sports, days, levels.
class SportChip extends StatelessWidget {
  const SportChip({
    super.key,
    required this.label,
    this.selected = false,
    this.dark = false,
    this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : AppColors.ink;
    final paper = dark ? Colors.black : AppColors.onInk;
    final color = selected ? paper : ink;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(
        button: onTap != null,
        selected: selected,
        child: Press(
          enabled: onTap != null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? ink : ink.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(courtRadius),
                border: Border.all(
                  color: selected
                      ? ink
                      : dark
                      ? const Color(0xFF4A4A4A)
                      : AppColors.line,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (kGameSports.contains(label)) ...[
                    BallDot(sport: label, size: 19),
                    const SizedBox(width: 8),
                  ] else if (icon != null) ...[
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontal strip that runs to the edges of the screen.
class EdgeStrip extends StatelessWidget {
  const EdgeStrip({super.key, required this.height, required this.children});
  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      children: children,
    ),
  );
}

/// One of two or three views of the same screen. The marker slides across.
class SegmentBar extends StatelessWidget {
  const SegmentBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 50,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: AppColors.raised,
      borderRadius: BorderRadius.circular(courtRadius),
    ),
    child: Stack(
      children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: AlignmentDirectional(
            labels.length < 2 ? 0 : index / (labels.length - 1) * 2 - 1,
            0,
          ),
          child: FractionallySizedBox(
            widthFactor: 1 / labels.length,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(courtRadius - 2),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (i != index) HapticFeedback.selectionClick();
                      onChanged(i);
                    },
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      child: FittedBox(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          style: TextStyle(
                            fontFamily: 'Body',
                            fontFamilyFallback: const ['BodyArabic'],
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: i == index
                                ? AppColors.onInk
                                : AppColors.muted,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// A small fact about a game or a player.
class Tag extends StatelessWidget {
  const Tag(
    this.label, {
    super.key,
    this.icon,
    this.color,
    this.onDark = false,
  });
  final String label;
  final IconData? icon;
  final Color? color;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final tint = onDark ? Colors.white : color ?? AppColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: tint),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tint,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// One circle per player: full for those who are in, open for free spots.
class SpotMeter extends StatelessWidget {
  const SpotMeter({
    super.key,
    required this.joined,
    required this.capacity,
    this.onDark = false,
    this.size = 9,
  });
  final int joined;
  final int capacity;
  final bool onDark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : AppColors.ink;
    final shown = capacity.clamp(1, 22);
    return Semantics(
      label: '$joined / $capacity',
      child: Wrap(
        spacing: size * .45,
        runSpacing: size * .45,
        children: [
          for (var i = 0; i < shown; i++)
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < joined * shown / (capacity < 1 ? 1 : capacity)
                    ? ink
                    : null,
                border: Border.all(
                  color: i < joined * shown / (capacity < 1 ? 1 : capacity)
                      ? ink
                      : ink.withValues(alpha: .5),
                  width: 1.3,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String message;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Rise(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
      child: Column(
        children: [
          // The same ball without its colour: nothing is happening yet.
          const Ball(sport: 'Basketball', size: 104, grey: true, touch: true),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: display(18)),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, height: 1.45),
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: action, onPressed: onTap),
        ],
      ),
    ),
  );
}

/// Holds the place of something still loading.
class LoadingBlock extends StatelessWidget {
  const LoadingBlock({super.key, this.height = 120});
  final double height;

  @override
  Widget build(BuildContext context) {
    final block = Container(
      height: height,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.raised,
        borderRadius: BorderRadius.circular(courtRadius),
      ),
    );
    return Semantics(
      label: tr('Loading'),
      child: MediaQuery.disableAnimationsOf(context)
          ? block
          : Shimmer.fromColors(
              baseColor: AppColors.raised,
              highlightColor: AppColors.night
                  ? const Color(0xFF333333)
                  : const Color(0xFFFBFBFB),
              period: const Duration(milliseconds: 1300),
              child: block,
            ),
    );
  }
}

String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.name,
    required this.size,
    this.photoUrl = '',
    this.ring,
  });
  final String name;
  final double size;
  final String photoUrl;
  final Color? ring;

  /// Shades apart enough to tell people from each other at a glance.
  static const _tints = [
    Color(0xFF3A3A3A),
    Color(0xFF5A5A5A),
    Color(0xFF2A2A2A),
    Color(0xFF747474),
    Color(0xFF4A4A4A),
    Color(0xFF666666),
  ];

  @override
  Widget build(BuildContext context) {
    final letters = Center(
      child: Text(
        initialsOf(name),
        textScaler: TextScaler.noScaling,
        style: display(
          size * .36,
          color: Colors.white,
          weight: FontWeight.w600,
        ),
      ),
    );
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _tints[name.hashCode.abs() % _tints.length],
        ),
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ring ?? AppColors.background, width: 2),
        ),
        child: photoUrl.isEmpty
            ? letters
            : CachedNetworkImage(
                imageUrl: photoUrl,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => letters,
              ),
      ),
    );
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.names,
    this.size = 30,
    this.max = 4,
    this.ring,
  });
  final List<String> names;
  final double size;
  final int max;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final shown = names.take(max).toList();
    final extra = names.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    if (count == 0) return const SizedBox.shrink();
    return SizedBox(
      width: size + (count - 1) * size * .8,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            PositionedDirectional(
              start: i * size * .8,
              child: Avatar(name: shown[i], size: size, ring: ring),
            ),
          if (extra > 0)
            PositionedDirectional(
              start: shown.length * size * .8,
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.raised,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ring ?? AppColors.background,
                    width: 2,
                  ),
                ),
                child: Text(
                  '+$extra',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: size * .32,
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.dark = false,
    this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final bool dark;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip == null ? null : tr(tooltip!),
    onPressed: onTap,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(46),
      backgroundColor: dark ? const Color(0xFF262626) : const Color(0xD9000000),
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white54,
    ),
    icon: Icon(icon, size: 20),
  );
}

class CounterButton extends StatelessWidget {
  const CounterButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip == null ? null : tr(tooltip!),
    onPressed: onTap == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            onTap!();
          },
    style: IconButton.styleFrom(
      backgroundColor: AppColors.raised,
      shape: const CircleBorder(),
    ),
    icon: Icon(icon, size: 19),
  );
}

const _greyMatrix = <double>[
  .299, .587, .114, 0, 0, //
  .299, .587, .114, 0, 0,
  .299, .587, .114, 0, 0,
  0, 0, 0, 1, 0,
];

/// A venue, bundled or online picture that never leaves a broken image. Black
/// and white in lists; a court shows its real colours on its own page.
class SportPicture extends StatelessWidget {
  const SportPicture({
    super.key,
    required this.url,
    required this.sport,
    this.inColour = false,
  });
  final String url;
  final String sport;
  final bool inColour;

  @override
  Widget build(BuildContext context) {
    const blank = ColoredBox(
      color: AppColors.dark2,
      child: CustomPaint(painter: CourtLines(Color(0xFF6A6A6A))),
    );
    if (url.isEmpty) return blank;
    final picture = url.startsWith('asset:')
        ? Image.asset(
            url.substring(6),
            fit: BoxFit.cover,
            cacheWidth: 1100,
            errorBuilder: (_, _, _) => blank,
          )
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => ColoredBox(color: AppColors.raised),
            errorWidget: (_, _, _) => blank,
          );
    return inColour
        ? picture
        : ColorFiltered(
            colorFilter: const ColorFilter.matrix(_greyMatrix),
            child: picture,
          );
  }
}

/// The lines of a court seen from above. [progress] draws them one after the
/// other, the way they are painted on a floor.
class CourtLines extends CustomPainter {
  const CourtLines(this.color, {this.progress = 1, this.width = 1.5});
  final Color color;
  final double progress;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final box = Rect.fromLTRB(
      size.width * .07,
      size.height * .08,
      size.width * .93,
      size.height * .92,
    );
    final tall = size.height > size.width;
    final c = box.center;
    final short = tall ? box.width : box.height;
    final paths = <Path>[
      Path()..addRect(box),
      tall
          ? (Path()
              ..moveTo(box.left, c.dy)
              ..lineTo(box.right, c.dy))
          : (Path()
              ..moveTo(c.dx, box.top)
              ..lineTo(c.dx, box.bottom)),
      Path()..addOval(Rect.fromCircle(center: c, radius: short * .17)),
      for (final side in const [-1.0, 1.0])
        tall
            ? (Path()..addRect(
                Rect.fromCenter(
                  center: Offset(
                    c.dx,
                    side < 0
                        ? box.top + box.height * .09
                        : box.bottom - box.height * .09,
                  ),
                  width: short * .4,
                  height: box.height * .18,
                ),
              ))
            : (Path()..addRect(
                Rect.fromCenter(
                  center: Offset(
                    side < 0
                        ? box.left + box.width * .09
                        : box.right - box.width * .09,
                    c.dy,
                  ),
                  width: box.width * .18,
                  height: short * .4,
                ),
              )),
    ];
    for (var i = 0; i < paths.length; i++) {
      final part = ((progress * 1.6 - i * .15) / 1).clamp(0.0, 1.0);
      if (part <= 0) continue;
      if (part >= 1) {
        canvas.drawPath(paths[i], paint);
        continue;
      }
      for (final metric in paths[i].computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * part), paint);
      }
    }
  }

  @override
  bool shouldRepaint(CourtLines old) =>
      old.progress != progress || old.color != color;
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton(this.court);
  final Court court;

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: AppRepository.instance.isFavorite(court.id),
    builder: (context, snapshot) {
      final saved = snapshot.data ?? false;
      return CircleIconButton(
        tooltip: tr(saved ? 'Remove from saved' : 'Save court'),
        icon: saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        onTap: court.id.isEmpty
            ? null
            : () => AppRepository.instance.toggleFavorite(court, !saved),
      );
    },
  );
}

/// How far a court is, or its area when my own place is unknown.
String courtPlace(Court court) {
  final km = court.distanceKmFrom(LocationService.instance.current.value);
  return [
    nearLabel(km),
    court.address,
  ].where((part) => part.isNotEmpty).join(' · ');
}

/// Our own players first, then Google.
bool hasRating(Court court) => court.rating.isNotEmpty || court.google != null;

class _Rating extends StatelessWidget {
  const _Rating(this.court);
  final Court court;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.star_rounded, color: AppColors.ink, size: 17),
      const SizedBox(width: 2),
      Text(
        court.rating.isNotEmpty
            ? court.rating
            : 'Google ${court.google!.label}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class CourtListCard extends StatelessWidget {
  const CourtListCard({super.key, required this.court});
  final Court court;

  @override
  Widget build(BuildContext context) => Press(
    child: InkWell(
      borderRadius: BorderRadius.circular(courtRadius),
      onTap: () => openPage(context, CourtDetailsScreen(court: court)),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(courtRadius),
              child: SizedBox(
                height: 196,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SportPicture(url: courtImage(court), sport: court.sport),
                    PositionedDirectional(
                      top: 8,
                      end: 8,
                      child: _FavoriteButton(court),
                    ),
                    PositionedDirectional(
                      start: 12,
                      bottom: 12,
                      child: BallDot(sport: court.sport, size: 34),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    court.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: display(16),
                  ),
                ),
                const SizedBox(width: 12),
                Text(court.price, style: display(14)),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: _CourtWhere(court)),
                if (hasRating(court)) ...[
                  const SizedBox(width: 8),
                  _Rating(court),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// The distance stands out; the address follows quietly.
class _CourtWhere extends StatelessWidget {
  const _CourtWhere(this.court);
  final Court court;

  @override
  Widget build(BuildContext context) => WithPlace(
    builder: (context, place) {
      final near = nearLabel(court.distanceKmFrom(place));
      return Text.rich(
        TextSpan(
          children: [
            if (near.isNotEmpty)
              TextSpan(
                text: '${tr(near)}  ',
                style: TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            TextSpan(text: tr(court.address)),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: AppColors.muted, fontSize: 13.5),
      );
    },
  );
}

class CourtCarouselCard extends StatelessWidget {
  const CourtCarouselCard({super.key, required this.court});
  final Court court;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 12),
    child: SizedBox(
      width: 236,
      child: Press(
        child: InkWell(
          borderRadius: BorderRadius.circular(courtRadius),
          onTap: () => openPage(context, CourtDetailsScreen(court: court)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(courtRadius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SportPicture(url: courtImage(court), sport: court.sport),
                      PositionedDirectional(
                        start: 10,
                        bottom: 10,
                        child: BallDot(sport: court.sport, size: 28),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      court.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: display(14),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    court.price,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              _CourtWhere(court),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The mark: a P whose round part holds the ball.
class PlayUpMark extends StatelessWidget {
  const PlayUpMark({super.key, required this.size, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'PlayUp',
    child: CustomPaint(
      size: Size.square(size),
      painter: MarkPainter(color ?? AppColors.ink),
    ),
  );
}

class MarkPainter extends CustomPainter {
  const MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final centre = Offset(s * .56, s * .37);
    final shape = Path.combine(
      PathOperation.union,
      Path()
        ..addRect(Rect.fromLTRB(s * .15, s * .04, s * .36, s * .97))
        ..addRect(Rect.fromLTRB(s * .15, s * .04, centre.dx, s * .70)),
      Path()..addOval(Rect.fromCircle(center: centre, radius: s * .33)),
    );
    canvas.drawPath(shape, Paint()..color = color);
    final ball = s * .42;
    canvas
      ..save()
      ..translate(centre.dx - ball / 2, centre.dy - ball / 2);
    const FlatBall('Basketball').paint(canvas, Size.square(ball));
    canvas.restore();
  }

  @override
  bool shouldRepaint(MarkPainter old) => old.color != color;
}

/// The name, in the widest and blackest type of the app.
class PlayUpName extends StatelessWidget {
  const PlayUpName({super.key, this.size = 22, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Text(
    'PLAYUP',
    textDirection: TextDirection.ltr,
    style: display(
      size,
      weight: FontWeight.w800,
      color: onDark ? Colors.white : null,
    ).copyWith(letterSpacing: -size * .045),
  );
}
