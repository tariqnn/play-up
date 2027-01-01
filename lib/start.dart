import 'package:cloud_firestore/cloud_firestore.dart';

import 'design_system.dart';
import 'games.dart';
import 'games_domain.dart';
import 'home.dart';
import 'kit.dart';
import 'main.dart';
import 'ui.dart';

/// Asked once: sports with a level, birth year and gender. The birth year
/// keeps children safe and gender opens women-only games.
class PlayerSetupScreen extends StatefulWidget {
  const PlayerSetupScreen({
    super.key,
    required this.profile,
    this.editing = false,
  });

  /// Opened later from the profile, to change sports and levels.
  final bool editing;
  final Map<String, dynamic> profile;

  @override
  State<PlayerSetupScreen> createState() => _PlayerSetupScreenState();
}

class _PlayerSetupScreenState extends State<PlayerSetupScreen> {
  static const _levels = ['Beginner', 'Intermediate', 'Advanced'];
  late final Map<String, String> _sports = {
    for (final sport in widget.profile['sports'] as List? ?? const [])
      if (kGameSports.contains(sport))
        sport.toString():
            ((widget.profile['skillLevels'] as Map?)?[sport] ?? 'Intermediate')
                .toString(),
  };
  late int? _birthYear = (widget.profile['birthYear'] as num?)?.toInt();
  late String _gender = (widget.profile['gender'] ?? '').toString();
  late bool _guardianOk = widget.profile['guardianOk'] == true;
  bool _saving = false;
  String? _error;

  int get _age =>
      _birthYear == null ? 0 : youngestAge(_birthYear!, DateTime.now());
  bool get _tooYoung => _birthYear != null && _age < 13;
  bool get _minor => _birthYear != null && !_tooYoung && _age < 18;
  bool get _ready =>
      _sports.isNotEmpty &&
      _birthYear != null &&
      !_tooYoung &&
      (!_minor || _guardianOk);

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FirebaseFirestore.instance.collection('users').doc(myId).update({
        'sports': _sports.keys.toList(),
        'skillLevels': _sports,
        'birthYear': _birthYear,
        'gender': _gender,
        'language': AppLang.code.value,
        'guardianOk': _guardianOk,
        // Children are not shown to strangers unless they choose it later.
        'publicProfile': widget.profile['publicProfile'] ?? !_minor,
        'setupComplete': true,
      });
      if (mounted && widget.editing) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = plainError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final thisYear = DateTime.now().year;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.editing)
              PageTopBar(
                title: 'Sports and levels',
                onBack: () => Navigator.of(context).pop(),
              )
            else ...[
              const Row(
                children: [
                  PlayUpMark(size: 46),
                  Spacer(),
                  LanguageButton(onDark: false),
                ],
              ),
              const SizedBox(height: 16),
              Text('What do you play?', style: display(27)),
            ],
            const SizedBox(height: 6),
            Text(
              'We use it to find games at your level.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 0,
              runSpacing: 9,
              children: [
                for (final sport in kGameSports)
                  SportChip(
                    label: sport,
                    icon: sportIcon(sport),
                    selected: _sports.containsKey(sport),
                    onTap: () => setState(
                      () =>
                          _sports.remove(sport) ??
                          (_sports[sport] = 'Intermediate'),
                    ),
                  ),
              ],
            ),
            for (final sport in _sports.keys) ...[
              const SizedBox(height: 16),
              Text('Your level in $sport', style: display(15)),
              const SizedBox(height: 8),
              SegmentBar(
                labels: _levels,
                index: _levels.indexOf(_sports[sport]!).clamp(0, 2),
                onChanged: (i) => setState(() => _sports[sport] = _levels[i]),
              ),
            ],
            const SizedBox(height: 26),
            Text('About you', style: display(20)),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _birthYear,
              menuMaxHeight: 360,
              decoration: InputDecoration(
                labelText: tr('Year of birth'),
                prefixIcon: const Icon(Icons.cake_outlined),
              ),
              items: [
                for (var year = thisYear - 6; year >= thisYear - 85; year--)
                  DropdownMenuItem(value: year, child: Text('$year')),
              ],
              onChanged: (year) => setState(() => _birthYear = year),
            ),
            if (_tooYoung) ...[
              const SizedBox(height: 10),
              const ErrorBanner(
                message: 'PlayUp is for players aged 13 and over.',
              ),
            ],
            if (_minor)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _guardianOk,
                onChanged: (value) =>
                    setState(() => _guardianOk = value ?? false),
                title: const Text(
                  'My parent or guardian knows and agrees that I use PlayUp.',
                ),
              ),
            const SizedBox(height: 14),
            SegmentBar(
              labels: const ['Male', 'Female', 'Skip'],
              index: switch (_gender) {
                'male' => 0,
                'female' => 1,
                _ => 2,
              },
              onChanged: (i) =>
                  setState(() => _gender = const ['male', 'female', ''][i]),
            ),
            const SizedBox(height: 8),
            Text(
              'Only used for women-only and mixed games. Nobody else sees it.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(message: _error!),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              label: widget.editing ? 'Save' : 'Start playing',
              busy: _saving,
              onPressed: _ready ? _save : null,
            ),
            if (!widget.editing)
              Center(
                child: TextButton(
                  onPressed: SocialAuth.signOutEverywhere,
                  child: const Text('Sign out'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The last tab for someone who is only looking around.
class GuestExitScreen extends StatelessWidget {
  const GuestExitScreen({super.key});

  Future<void> _go(BuildContext context, {required bool signUp}) async {
    await openPage(context, AuthScreen(signUp: signUp));
  }

  @override
  Widget build(BuildContext context) => AppScrollPage(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(children: [Spacer(), LanguageButton(onDark: false)]),
        const SizedBox(height: 20),
        const PlayUpMark(size: 84),
        const SizedBox(height: 18),
        Text('Ready to play?', style: display(30, weight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(
          'An account lets you join games, book courts, chat with your team and build your rating.',
          style: TextStyle(color: AppColors.muted, height: 1.5),
        ),
        const SizedBox(height: 26),
        PrimaryButton(
          label: 'Create account',
          onPressed: () => _go(context, signUp: true),
        ),
        const SizedBox(height: 10),
        SecondaryButton(
          label: 'I have an account',
          onPressed: () => _go(context, signUp: false),
        ),
      ],
    ),
  );
}
