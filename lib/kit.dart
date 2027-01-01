import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/services.dart';

import 'design_system.dart';
import 'location_service.dart';
import 'main.dart';
import 'ui.dart';

/// PlayUp's shared building blocks.

const _sportLooks = <String, (IconData, Color)>{
  'basketball': (Icons.sports_basketball_rounded, Color(0xFFF08A3C)),
  '3x3 basketball': (Icons.sports_basketball_rounded, Color(0xFFF08A3C)),
  'football': (Icons.sports_soccer_rounded, Color(0xFF2FA866)),
  'padel': (Icons.sports_tennis_rounded, Color(0xFF3F8CFF)),
  'tennis': (Icons.sports_tennis_rounded, Color(0xFFB0A61E)),
  'volleyball': (Icons.sports_volleyball_rounded, Color(0xFFE0567A)),
  'running': (Icons.directions_run_rounded, Color(0xFF12A5A5)),
  'cycling': (Icons.directions_bike_rounded, Color(0xFF8A63F5)),
  'dodgeball': (Icons.sports_handball_rounded, Color(0xFFD9603B)),
  'badminton': (Icons.sports_tennis_rounded, Color(0xFF3F8CFF)),
  'fitness': (Icons.fitness_center_rounded, Color(0xFF6540F0)),
};

IconData sportIcon(String sport) =>
    _sportLooks[sport.toLowerCase()]?.$1 ?? Icons.sports_rounded;
Color sportColor(String sport) =>
    _sportLooks[sport.toLowerCase()]?.$2 ?? const Color(0xFF6540F0);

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
            style: IconButton.styleFrom(backgroundColor: AppColors.surface),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: display(onBack == null ? 26 : 20),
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
        child: Semantics(header: true, child: Text(title, style: display(18))),
      ),
      if (onSeeAll != null)
        TextButton(onPressed: onSeeAll, child: Text(action)),
    ],
  );
}

class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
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
  Widget build(BuildContext context) {
    final fill = color ?? AppColors.surface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color:
            borderColor ??
            (color == null && AppColors.night
                ? AppColors.line
                : Colors.transparent),
        width: borderColor == null ? 1 : 1.6,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: AppColors.night || color != null
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0F0B1230),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: fill,
        shape: shape,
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

  /// The bright green button, for dark panels.
  final bool go;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: go
          ? FilledButton.styleFrom(
              backgroundColor: AppColors.lime,
              foregroundColor: AppColors.dark,
              minimumSize: const Size(48, 52),
            )
          : null,
      onPressed: onPressed == null || busy
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!();
            },
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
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
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: OutlinedButton(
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
    final color = dark
        ? (selected ? AppColors.dark : Colors.white)
        : (selected ? Colors.white : AppColors.ink);
    final fill = dark
        ? (selected ? Colors.white : const Color(0xFF2A3264))
        : (selected ? AppColors.violetFill : AppColors.surface);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(
        button: onTap != null,
        selected: selected,
        child: Material(
          color: fill,
          shape: StadiumBorder(
            side: BorderSide(color: dark || selected ? fill : AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 7),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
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

/// One of two or three views of the same screen.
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
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.raised,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == index,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index
                        ? (AppColors.night
                              ? AppColors.violetFill
                              : AppColors.surface)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: FittedBox(
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: i == index
                            ? (AppColors.night ? Colors.white : AppColors.ink)
                            : AppColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: onDark
            ? Colors.white.withValues(alpha: .14)
            : color == null
            ? AppColors.raised
            : color!.withValues(alpha: AppColors.night ? .2 : .12),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tint),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tint,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One mark per place in the game: filled for players, open for free spots.
class SpotMeter extends StatelessWidget {
  const SpotMeter({
    super.key,
    required this.joined,
    required this.capacity,
    this.onDark = false,
  });
  final int joined;
  final int capacity;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final free = onDark ? AppColors.lime : AppColors.green;
    final taken = onDark ? Colors.white : AppColors.violet;
    return Semantics(
      label: '$joined / $capacity',
      child: Row(
        children: [
          for (var i = 0; i < capacity.clamp(1, 16); i++)
            Expanded(
              child: Container(
                height: 7,
                margin: const EdgeInsetsDirectional.only(end: 3),
                decoration: BoxDecoration(
                  color: i < joined * capacity.clamp(1, 16) / capacity
                      ? taken
                      : Colors.transparent,
                  border: Border.all(
                    color: i < joined * capacity.clamp(1, 16) / capacity
                        ? taken
                        : free,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(4),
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
  Widget build(BuildContext context) => CardBox(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.violet.withValues(alpha: .13),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, color: AppColors.violet, size: 30),
        ),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: display(17)),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.45),
        ),
        const SizedBox(height: 18),
        PrimaryButton(label: action, onPressed: onTap),
      ],
    ),
  );
}

/// A grey block that holds the place of something still loading.
class LoadingBlock extends StatelessWidget {
  const LoadingBlock({super.key, this.height = 120});
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: AppColors.raised,
      borderRadius: BorderRadius.circular(22),
    ),
  );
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

  static const _tints = [
    Color(0xFF6540F0),
    Color(0xFF2B6FE0),
    Color(0xFF0F8A8A),
    Color(0xFFC0487A),
    Color(0xFFB8651B),
    Color(0xFF2C8A4B),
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
          border: Border.all(color: ring ?? AppColors.surface, width: 2),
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
                    color: ring ?? AppColors.surface,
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
      backgroundColor: dark
          ? Colors.white.withValues(alpha: .14)
          : const Color(0xE60B1230),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    icon: Icon(icon, size: 19),
  );
}

/// A venue, bundled or online picture that never leaves a broken image.
class SportPicture extends StatelessWidget {
  const SportPicture({super.key, required this.url, required this.sport});
  final String url;
  final String sport;

  @override
  Widget build(BuildContext context) {
    final blank = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(sportColor(sport), AppColors.dark, .35)!,
            AppColors.dark,
          ],
        ),
      ),
      child: Center(
        child: Icon(sportIcon(sport), color: Colors.white38, size: 54),
      ),
    );
    if (url.startsWith('asset:')) {
      return Image.asset(
        url.substring(6),
        fit: BoxFit.cover,
        cacheWidth: 1100,
        errorBuilder: (_, _, _) => blank,
      );
    }
    if (url.isEmpty) return blank;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, _) => ColoredBox(color: AppColors.raised),
      errorWidget: (_, _, _) => blank,
    );
  }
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

/// How far a court is, or its area when the phone's place is unknown.
String courtPlace(Court court) {
  final location = LocationService.instance.current.value;
  final km = court.distanceKmFrom(location);
  return km == null || km > 100
      ? court.address
      : '${court.distanceFrom(location)} · ${court.address}';
}

bool hasRating(Court court) =>
    RegExp(r'^\d(\.\d)?( ?\(\d+\))?$').hasMatch(court.rating.trim());

class CourtListCard extends StatelessWidget {
  const CourtListCard({super.key, required this.court});
  final Court court;

  @override
  Widget build(BuildContext context) => CardBox(
    padding: EdgeInsets.zero,
    onTap: () => openPage(context, CourtDetailsScreen(court: court)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 168,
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
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xE60B1230),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    court.price,
                    style: display(13.5, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: sportColor(court.sport).withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  sportIcon(court.sport),
                  color: sportColor(court.sport),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      court.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: display(15.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      courtPlace(court),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (hasRating(court)) ...[
                const Icon(Icons.star_rounded, color: AppColors.gold, size: 19),
                Text(
                  court.rating,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class CourtCarouselCard extends StatelessWidget {
  const CourtCarouselCard({super.key, required this.court});
  final Court court;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 12),
    child: SizedBox(
      width: 214,
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        color: AppColors.dark,
        child: InkWell(
          onTap: () => openPage(context, CourtDetailsScreen(court: court)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              SportPicture(url: courtImage(court), sport: court.sport),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [.25, 1],
                    colors: [Color(0x000B1230), Color(0xF00B1230)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      court.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: display(15, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      courtPlace(court),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFCBD2EE),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      court.price,
                      style: display(13, color: AppColors.lime),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The P from the app icon.
class PlayUpMark extends StatelessWidget {
  const PlayUpMark({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'PlayUp',
    child: CustomPaint(size: Size.square(size), painter: const _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Traced from the app icon on a 230 x 180 area.
    final scale = size.width / 230;
    canvas
      ..save()
      ..translate(0, (size.height - 180 * scale) / 2)
      ..scale(scale);
    final path = Path()
      ..moveTo(77, 0)
      ..lineTo(166, 0)
      ..arcToPoint(const Offset(166, 124), radius: const Radius.circular(62))
      ..lineTo(90, 124)
      ..quadraticBezierTo(82, 124, 78, 132)
      ..lineTo(59, 178)
      ..lineTo(0, 178)
      ..lineTo(33, 101)
      ..quadraticBezierTo(44, 73, 72, 73)
      ..lineTo(161, 73)
      ..arcToPoint(
        const Offset(161, 52),
        radius: const Radius.circular(10.5),
        clockwise: false,
      )
      ..lineTo(55, 52)
      ..close();
    canvas
      ..drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..shader = const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF7C3AED), Color(0xFF6A62F2), Color(0xFF7FE0C0)],
            stops: [0, .55, 1],
          ).createShader(const Rect.fromLTWH(0, 0, 230, 180)),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}

/// The name as it is written on the app icon.
class PlayUpName extends StatelessWidget {
  const PlayUpName({super.key, this.size = 22, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'Play',
          style: TextStyle(color: onDark ? Colors.white : AppColors.ink),
        ),
        TextSpan(
          text: 'Up',
          style: TextStyle(color: onDark ? AppColors.lime : AppColors.green),
        ),
      ],
    ),
    textDirection: TextDirection.ltr,
    style: display(
      size,
      weight: FontWeight.w800,
    ).copyWith(fontStyle: FontStyle.italic),
  );
}
