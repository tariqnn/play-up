import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show
        defaultTargetPlatform,
        kIsWeb,
        TargetPlatform,
        kDebugMode,
        kReleaseMode;
import 'package:flutter/cupertino.dart' hide Text;
import 'ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import 'firebase_options.dart';
import 'more_screens2.dart';
import 'more_screens3.dart';
import 'booking_domain.dart';
import 'booking_presentation.dart';
import 'deep_link_routes.dart';
import 'design_system.dart';

import 'ball.dart';
import 'booking.dart';
import 'games.dart';
import 'home.dart';
import 'start.dart';
import 'social.dart';
import 'courts.dart';
import 'kit.dart';
import 'location_service.dart';
import 'near.dart';
import 'welcome.dart';
import 'community_owner.dart';

export 'ball.dart';
export 'design_system.dart' show AppColors, courtRadius, digits, display;
export 'kit.dart';
export 'near.dart';
export 'radar.dart';
export 'welcome.dart';
export 'booking.dart';
export 'games.dart';
export 'game_screen.dart';
export 'home.dart';
export 'courts.dart';
export 'start.dart';
export 'social.dart';
export 'rewards.dart';
export 'profile_screen.dart' show ProfileOverviewScreen;

const useFirebaseEmulators = bool.fromEnvironment('USE_FIREBASE_EMULATORS');

void validateFirebaseEnvironment({
  required bool useEmulators,
  required bool isRelease,
}) {
  if (useEmulators && isRelease) {
    throw StateError(
      'Release builds cannot connect to Firebase emulators or use UAT credentials.',
    );
  }
}

const privacyPolicyUrl = String.fromEnvironment(
  'PRIVACY_POLICY_URL',
  defaultValue: 'https://play-up.fit/privacy',
);
const termsOfServiceUrl = String.fromEnvironment(
  'TERMS_OF_SERVICE_URL',
  defaultValue: 'https://play-up.fit/terms',
);
const firebaseAppCheckWebKey = String.fromEnvironment(
  'FIREBASE_APP_CHECK_WEB_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  validateFirebaseEnvironment(
    useEmulators: useFirebaseEmulators,
    isRelease: kReleaseMode,
  );
  unawaited(BallArt.load());
  await ThemeController.initialize();
  await AppLang.initialize();
  // The ball is on the screen while everything else gets ready.
  runApp(const PlayUpStart(prepare: _prepare));
}

Future<void> _prepare() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await _configureAppCheck();
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
  );
  if (useFirebaseEmulators) {
    final emulatorHost =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
    FirebaseFunctions.instanceFor(
      region: 'me-central1',
    ).useFunctionsEmulator(emulatorHost, 5001);
    const testEmail = String.fromEnvironment('UAT_TEST_EMAIL');
    const testPassword = String.fromEnvironment('UAT_TEST_PASSWORD');
    if (testEmail.isNotEmpty && testPassword.isNotEmpty) {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: testEmail,
        password: testPassword,
      );
    }
  }
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  unawaited(DeepLinkService.start());
  unawaited(LocationService.instance.initialize());
  if (!useFirebaseEmulators) unawaited(_configureMessaging());
}

/// The first frame: the same ball the app waits with, until the app is ready.
class PlayUpStart extends StatefulWidget {
  const PlayUpStart({super.key, required this.prepare});
  final Future<void> Function() prepare;

  @override
  State<PlayUpStart> createState() => _PlayUpStartState();
}

class _PlayUpStartState extends State<PlayUpStart> {
  late Future<void> ready = widget.prepare();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, start) {
      final done = start.connectionState == ConnectionState.done;
      if (done && !start.hasError) return const PlayUpApp();
      final mode = ThemeController.mode.value;
      AppColors.night =
          mode == ThemeMode.dark ||
          mode == ThemeMode.system &&
              MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(AppLang.code.value),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: playUpTheme(
          AppColors.night ? Brightness.dark : Brightness.light,
        ),
        home: done
            ? StartupErrorScreen(
                onRetry: () => setState(() {
                  ready = widget.prepare();
                }),
              )
            : const LaunchLoadingScreen(),
      );
    },
  );
}

Future<void> _configureAppCheck() async {
  if (useFirebaseEmulators || kDebugMode) return;
  if (kIsWeb) {
    if (firebaseAppCheckWebKey.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(
        providerWeb: ReCaptchaV3Provider(firebaseAppCheckWebKey),
      );
    }
    return;
  }
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> _configureMessaging() async {
  try {
    // Asked once someone has an account and games to hear about, never over the
    // first page.
    FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user == null || user.isAnonymous) return;
      try {
        await FirebaseMessaging.instance.requestPermission();
      } catch (_) {
        // No notifications on this device; everything else still works.
      }
      unawaited(_syncFcmToken());
    });
    FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      unawaited(_saveFcmToken(token));
    });
  } catch (_) {
    // Messaging can be unavailable on some debug targets; app startup should continue.
  }
}

Future<void> _syncFcmToken() async {
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) await _saveFcmToken(token);
  } catch (_) {
    // Token access depends on device services; failure should not block app use.
  }
}

Future<void> _saveFcmToken(String token) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null || FirebaseAuth.instance.currentUser?.isAnonymous == true) {
    return;
  }
  try {
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'fcmTokens': FieldValue.arrayUnion([token]),
      'lastFcmTokenUpdatedAt': FieldValue.serverTimestamp(),
    });
  } catch (_) {
    // Profiles can be created shortly after auth on first launch; retry happens
    // on token refresh or next startup.
  }
}

Future<void> showAdaptiveMessage(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  } else {
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.info_outline),
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

/// Maps raw Firebase/plugin errors to friendly, human messages.
String friendlyAuthError(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address doesn\'t look right. Please check it.';
      case 'user-not-found':
        return 'Email or password is incorrect. Please try again.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect. Please try again.';
      case 'email-already-in-use':
        return 'An account already exists with this email. Try signing in.';
      case 'weak-password':
        return 'Password is too weak — use at least 8 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Check your network and try again.';
      case 'user-disabled':
        return 'This account has been disabled. Contact support.';
      case 'configuration-not-found':
        return error.message ??
            'This sign-in provider is not configured for this app build.';
      case 'requires-recent-login':
        return 'Please sign in again to confirm this action.';
      default:
        return error.message ?? 'Something went wrong. Please try again.';
    }
  }
  final text = error.toString();
  if (text.contains('canceled') || text.contains('cancelled')) {
    return 'Sign-in was cancelled.';
  }
  if (text.contains('network')) {
    return 'No internet connection. Check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}

/// Formats an integer with thousands separators, e.g. 3250 -> "3,250".
String formatThousands(int value) {
  final s = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
    buffer.write(s[i]);
  }
  return buffer.toString();
}

/// Real Google / Apple sign-in that federate into Firebase Auth.
class SocialAuth {
  static bool _googleReady = false;

  /// Web (server) OAuth client of the Firebase project — required so Google
  /// returns an ID token that Firebase Auth accepts.
  static const _serverClientId =
      '634238605050-qdp7hs2bsu4t1c7s8q9s34iajajamn7u.apps.googleusercontent.com';
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  static bool get googleAvailable =>
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.iOS ||
      _iosClientId.isNotEmpty;

  /// Apple requires an enabled Firebase provider plus Apple Developer
  /// credentials. Keep the button out of production builds until both exist.
  static bool get appleAvailable =>
      const bool.fromEnvironment('APPLE_SIGN_IN_ENABLED') &&
      defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> signOutEverywhere() async {
    await AppRepository.instance.removeCurrentPushToken();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Google may not have been initialised; ignore.
    }
    await FirebaseAuth.instance.signOut();
  }

  static Future<UserCredential> google() async {
    final signIn = GoogleSignIn.instance;
    if (!_googleReady) {
      final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
      if (isIos && _iosClientId.isEmpty) {
        throw FirebaseAuthException(
          code: 'configuration-not-found',
          message:
              'Google sign-in needs the iOS OAuth client for com.playup.playu.',
        );
      }
      await signIn.initialize(
        clientId: isIos ? _iosClientId : null,
        serverClientId: _serverClientId,
      );
      _googleReady = true;
    }
    final account = await signIn.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw FirebaseAuthException(
        code: 'missing-id-token',
        message: 'Google sign-in could not complete. Please try again.',
      );
    }
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    return FirebaseAuth.instance.signInWithCredential(credential);
  }

  static Future<UserCredential> apple() async {
    final rawNonce = base64Url
        .encode(
          List<int>.generate(32, (_) => math.Random.secure().nextInt(256)),
        )
        .replaceAll('=', '');
    final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();
    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: hashedNonce,
    );
    final oauthCredential = OAuthProvider(
      'apple.com',
    ).credential(idToken: appleCredential.identityToken, rawNonce: rawNonce);
    final result = await FirebaseAuth.instance.signInWithCredential(
      oauthCredential,
    );
    final displayName = [
      appleCredential.givenName,
      appleCredential.familyName,
    ].whereType<String>().join(' ').trim();
    if (displayName.isNotEmpty) {
      await result.user?.updateDisplayName(displayName);
    }
    return result;
  }
}

/// Enters the app with a real Firebase anonymous session. Guest access fails
/// closed when anonymous authentication is not configured.
Future<void> enterAsGuest(BuildContext context) async {
  try {
    await FirebaseAuth.instance.signInAnonymously();
  } catch (error) {
    if (!context.mounted) return;
    await showAdaptiveMessage(
      context,
      title: 'Guest access unavailable',
      message:
          'Guest browsing is temporarily unavailable. Sign in or create an account to continue.',
    );
    return;
  }
  if (!context.mounted) return;
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// Waits for the root AuthGate to observe a newly signed-in Firebase user
/// before dismissing the login route. Firebase persists credentials before
/// every authStateChanges listener has rebuilt its widget tree; popping the
/// login page immediately can briefly expose the stale welcome screen.
Future<void> _finishSignIn(BuildContext context, User user) async {
  try {
    await FirebaseAuth.instance
        .authStateChanges()
        .firstWhere((current) => current?.uid == user.uid)
        .timeout(const Duration(seconds: 10));
  } catch (_) {
    // Firebase has already returned a signed-in UserCredential. If the
    // listener notification is delayed, keep the persisted session and still
    // let AuthGate resolve from Firebase's current user.
  }
  await WidgetsBinding.instance.endOfFrame;
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
}

final appNavigatorKey = GlobalKey<NavigatorState>();

class PlayUpApp extends StatelessWidget {
  const PlayUpApp({super.key});
  static (bool, String)? _shown;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([ThemeController.mode, AppLang.code]),
    builder: (context, _) {
      final mode = ThemeController.mode.value;
      AppColors.night =
          mode == ThemeMode.dark ||
          mode == ThemeMode.system &&
              MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      // The colours and words are read while building, so everything on
      // screen is built again when either of them changes.
      final night = AppColors.night;
      final look = (night, AppLang.code.value);
      if (_shown != null && _shown != look) refreshWholeApp();
      _shown = look;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: (night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: AppColors.surface,
              systemNavigationBarIconBrightness: night
                  ? Brightness.light
                  : Brightness.dark,
            ),
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          scaffoldMessengerKey: appMessengerKey,
          title: 'PlayUp',
          debugShowCheckedModeBanner: false,
          locale: Locale(AppLang.code.value),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: playUpTheme(night ? Brightness.dark : Brightness.light),
          home: const PlatformStatusGate(
            child: BiometricGate(child: AuthGate()),
          ),
        ),
      );
    },
  );
}

class PlatformStatusGate extends StatelessWidget {
  const PlatformStatusGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('platformConfig')
          .doc('general')
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        if (data?['maintenanceMode'] == true) {
          return MaintenanceScreen(
            message:
                data?['maintenanceMessage']?.toString().trim().isNotEmpty ==
                    true
                ? data!['maintenanceMessage'].toString()
                : 'PlayUp is receiving a scheduled update. Please try again shortly.',
            supportEmail: data?['supportEmail']?.toString() ?? '',
          );
        }
        return child;
      },
    );
  }
}

class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({
    super.key,
    required this.message,
    required this.supportEmail,
  });

  final String message;
  final String supportEmail;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PlayUpMark(size: 64),
                    const SizedBox(height: 24),
                    Text(
                      'We will be right back',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        height: 1.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (supportEmail.trim().isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SelectableText(
                        supportEmail,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class PlayUpPageTransitionsBuilder extends PageTransitionsBuilder {
  const PlayUpPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.isFirst) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: Tween<double>(begin: .72, end: 1).animate(curved),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(.08, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class ThemeController {
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);
  static Future<void> initialize() async {
    final value =
        (await SharedPreferences.getInstance()).getString('theme_mode') ??
        'system';
    mode.value = ThemeMode.values.firstWhere(
      (item) => item.name == value,
      orElse: () => ThemeMode.system,
    );
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    await (await SharedPreferences.getInstance()).setString(
      'theme_mode',
      value.name,
    );
  }
}

class ThemeModeTile extends StatelessWidget {
  const ThemeModeTile({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: ThemeController.mode,
    builder: (context, value, _) => ListTile(
      leading: const Icon(CupertinoIcons.moon_stars),
      title: const Text('Black or white'),
      subtitle: Text(
        value == ThemeMode.system
            ? 'Like my phone'
            : value == ThemeMode.dark
            ? 'Black'
            : 'White',
      ),
      trailing: DropdownButton<ThemeMode>(
        value: value,
        items: const [
          DropdownMenuItem(
            value: ThemeMode.system,
            child: Text('Like my phone'),
          ),
          DropdownMenuItem(value: ThemeMode.light, child: Text('White')),
          DropdownMenuItem(value: ThemeMode.dark, child: Text('Black')),
        ],
        onChanged: (mode) {
          if (mode != null) ThemeController.set(mode);
        },
      ),
    ),
  );
}

final appMessengerKey = GlobalKey<ScaffoldMessengerState>();

class DeepLinkService {
  static const _pendingBookingKey = 'pending_booking_invite';
  static const _pendingMatchKey = 'pending_match_invite';
  static final _links = AppLinks();
  static StreamSubscription<User?>? _authChanges;

  static Future<void> start() async {
    final initial = await _links.getInitialLink();
    if (initial != null) await _handle(initial);
    _links.uriLinkStream.listen(_handle);
    _authChanges ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null && !user.isAnonymous) unawaited(consumePending());
    });
  }

  static Future<void> _handle(Uri uri) async {
    final invite = parsePlayUpInvite(uri);
    if (invite == null) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      final prefs = await SharedPreferences.getInstance();
      final key = invite.type == PlayUpInviteType.booking
          ? _pendingBookingKey
          : _pendingMatchKey;
      await prefs.setString(key, invite.id);
      return;
    }
    switch (invite.type) {
      case PlayUpInviteType.booking:
        await _joinBooking(invite.id);
        break;
      case PlayUpInviteType.match:
        await _joinMatch(invite.id);
        break;
    }
  }

  static Future<void> consumePending() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    final prefs = await SharedPreferences.getInstance();
    final bookingToken = prefs.getString(_pendingBookingKey);
    if (bookingToken != null && await _joinBooking(bookingToken)) {
      await prefs.remove(_pendingBookingKey);
    }
    final matchId = prefs.getString(_pendingMatchKey);
    if (matchId != null && await _joinMatch(matchId)) {
      await prefs.remove(_pendingMatchKey);
    }
  }

  static Future<bool> _joinBooking(String token) async {
    try {
      await AppRepository.instance.joinBookingInvite(token);
      appMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('You joined the booking.')),
      );
      return true;
    } catch (error) {
      appMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
      return false;
    }
  }

  /// An invite opens the game. The player reads it and then decides.
  static Future<bool> _joinMatch(String matchId) async {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return false;
    openFromAlert(navigator, {'matchId': matchId});
    return true;
  }
}

class BiometricService {
  static const _key = 'biometric_unlock_enabled';
  static final _auth = LocalAuthentication();
  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  static Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(bool value) async {
    if (value && !await authenticate()) {
      throw const DomainValidationException(
        'Biometric verification was not completed.',
      );
    }
    await (await SharedPreferences.getInstance()).setBool(_key, value);
  }

  static Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock your PlayUp account',
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

class BiometricGate extends StatefulWidget {
  const BiometricGate({super.key, required this.child});
  final Widget child;
  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate> {
  bool loading = true;
  bool unlocked = false;
  @override
  void initState() {
    super.initState();
    _unlock();
  }

  Future<void> _unlock() async {
    final required =
        FirebaseAuth.instance.currentUser != null &&
        await BiometricService.isEnabled();
    final ok = !required || await BiometricService.authenticate();
    if (mounted) {
      setState(() {
        loading = false;
        unlocked = ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const LaunchLoadingScreen();
    if (unlocked) return widget.child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.lock_shield_fill,
                  size: 64,
                  color: AppColors.purple,
                ),
                const SizedBox(height: 18),
                const Text(
                  'PlayUp is locked',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Verify with your device biometrics to continue.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                PrimaryButton(label: 'Unlock', onPressed: _unlock),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Sign out instead',
                  onPressed: () async {
                    await SocialAuth.signOutEverywhere();
                    if (mounted) setState(() => unlocked = true);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BiometricSettingsTile extends StatefulWidget {
  const BiometricSettingsTile({super.key});
  @override
  State<BiometricSettingsTile> createState() => _BiometricSettingsTileState();
}

class _BiometricSettingsTileState extends State<BiometricSettingsTile> {
  bool loading = true, available = false, enabled = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final values = await Future.wait([
      BiometricService.isAvailable(),
      BiometricService.isEnabled(),
    ]);
    if (mounted) {
      setState(() {
        available = values[0];
        enabled = values[1];
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    value: enabled,
    onChanged: !available || loading
        ? null
        : (value) async {
            try {
              await BiometricService.setEnabled(value);
              if (!mounted) return;
              setState(() => enabled = value);
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error.toString())));
              }
            }
          },
    secondary: const Icon(CupertinoIcons.lock_shield),
    title: const Text('Biometric unlock'),
    subtitle: Text(
      available
          ? 'Use Face ID, Touch ID, or Android biometrics'
          : 'No device biometrics are enrolled',
    ),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LaunchLoadingScreen();
        }
        final user = snapshot.data;
        if (user == null) return const WelcomeScreen();
        return FutureBuilder<void>(
          future: AppRepository.instance.ensureUserProfile(user),
          builder: (context, readySnapshot) {
            if (readySnapshot.connectionState == ConnectionState.waiting) {
              return const LaunchLoadingScreen();
            }
            if (readySnapshot.hasError) {
              return const StartupErrorScreen();
            }
            return StreamBuilder<Map<String, dynamic>>(
              stream: AppRepository.instance.currentUserDoc(),
              builder: (context, profileSnapshot) {
                if (profileSnapshot.hasError) {
                  return const StartupErrorScreen();
                }
                if (!profileSnapshot.hasData) {
                  return const LaunchLoadingScreen();
                }
                final profile = profileSnapshot.data!;
                if (profile['mustChangePassword'] == true) {
                  return const RequiredPasswordChangeScreen();
                }
                final role = profile['role']?.toString() ?? 'player';
                if (!user.isAnonymous && !user.emailVerified) {
                  return const EmailVerificationScreen();
                }
                if (role == 'academyOwner' ||
                    role == 'courtOwner' ||
                    role == 'academyStaff') {
                  return const AcademyModeDashboard(standalone: true);
                }
                if (role == 'communityOwner') {
                  return const CommunityModeDashboard();
                }
                if (!user.isAnonymous &&
                    (profile['setupComplete'] != true ||
                        profile['birthYear'] == null)) {
                  return PlayerSetupScreen(profile: profile);
                }
                return const MainShell();
              },
            );
          },
        );
      },
    );
  }
}

class AppRepository {
  AppRepository._();

  static final instance = AppRepository._();
  final _db = FirebaseFirestore.instance;
  final _functions = FirebaseFunctions.instanceFor(region: 'me-central1');

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');
  CollectionReference<Map<String, dynamic>> get _matches =>
      _db.collection('matches');
  CollectionReference<Map<String, dynamic>> get _supportTickets =>
      _db.collection('supportTickets');
  CollectionReference<Map<String, dynamic>> get _userBlocks =>
      _db.collection('userBlocks');

  Future<void> ensureUserProfile(User user) async {
    // Guest mode is deliberately account-less. Do not create loyalty,
    // achievement, profile, or points data for anonymous visitors.
    if (user.isAnonymous) return;
    final ref = _users.doc(user.uid);
    final snap = await ref.get();
    final name = displayNameFor(user);
    if (snap.exists) {
      await ref.set({
        'lastSeenAt': FieldValue.serverTimestamp(),
        if (user.email != null) 'email': user.email,
        'displayName': name,
      }, SetOptions(merge: true));
    } else {
      await ref.set({
        'uid': user.uid,
        'displayName': name,
        'email': user.email,
        'isGuest': user.isAnonymous,
        'city':
            LocationService.instance.current.value?.label ?? 'Location not set',
        'level': 1,
        'rankTitle': 'Rookie',
        'xp': 0,
        'nextLevelXp': 500,
        'points': 0,
        'rating': 0.0,
        'reliability': 100,
        'matches': 0,
        'winRate': 0,
        'sports': <String>[],
        'setupComplete': false,
        'notificationPreferences': <String, bool>{
          'bookingReminders': true,
          'matchInvites': true,
          'rewardsAndOffers': true,
          'academyAnnouncements': false,
          'systemUpdates': true,
        },
        'privacyPreferences': <String, bool>{
          'publicProfile': true,
          'showActivity': true,
          'allowInvites': true,
        },
        'role': 'player',
        'permissions': <String>[],
        'suspended': false,
        'createdAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<Map<String, dynamic>> ensureAndLoadProfile(User user) async {
    if (user.isAnonymous) return const <String, dynamic>{'role': 'guest'};
    await ensureUserProfile(user);
    final snapshot = await _users.doc(user.uid).get();
    return snapshot.data() ?? const <String, dynamic>{'role': 'player'};
  }

  /// Resolves a sensible display name for any auth type.
  static String displayNameFor(User user) {
    final name = user.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = user.email ?? '';
    if (email.contains('@')) {
      final prefix = email.split('@').first.replaceAll(RegExp(r'[._-]+'), ' ');
      return prefix
          .split(' ')
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1))
          .join(' ');
    }
    return 'Guest Player';
  }

  /// Live snapshot of the signed-in user's profile document.
  Stream<Map<String, dynamic>> currentUserDoc() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const {});
    return _users.doc(uid).snapshots().map((s) => s.data() ?? const {});
  }

  /// Persists the user's chosen city/area so every screen updates live.
  Future<void> updateCity(String city) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || city.trim().isEmpty) return;
    try {
      await _users.doc(uid).set({'city': city.trim()}, SetOptions(merge: true));
    } catch (error) {
      debugPrint('updateCity skipped: $error');
    }
  }

  Future<void> updatePreferences({
    Map<String, bool>? notifications,
    Map<String, bool>? privacy,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException(
        'Sign in to save your preferences.',
      );
    }
    await _users.doc(user.uid).set({
      'notificationPreferences': ?notifications,
      'privacyPreferences': ?privacy,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> removeCurrentPushToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous || kIsWeb) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      await _users.doc(user.uid).update({
        'fcmTokens': FieldValue.arrayRemove([token]),
        'lastFcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      });
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Signing out must still work when push services are unavailable.
    }
  }

  Future<void> deleteMyAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('No account is signed in.');
    }
    try {
      await _functions.httpsCallable('deleteMyAccount').call();
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'Your account could not be deleted.',
      );
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> myBookings() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _bookings
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> myBookingParticipation() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _bookings
        .where('participants', arrayContains: uid)
        .orderBy('startUtc')
        .snapshots();
  }

  Future<bool> canCreateExternalMatches() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    final profile = (await _users.doc(uid).get()).data() ?? const {};
    final permissions = List<String>.from(
      profile['permissions'] as List? ?? const [],
    );
    return profile['role'] == 'superAdmin' ||
        permissions.contains('matchmaking.manage');
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> openMatches() {
    return _matches
        .where('status', isEqualTo: 'open')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots();
  }

  Stream<List<OpenMatch>> myUpcomingMatches() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _matches
        .where('players', arrayContains: uid)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => OpenMatch.fromMap(doc.data(), id: doc.id))
              .where(
                (match) =>
                    match.startUtc == null ||
                    match.startUtc!.isAfter(DateTime.now()),
              )
              .toList(),
        );
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> myMatches() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _matches.where('players', arrayContains: uid).snapshots();
  }

  Future<Map<String, dynamic>> quoteBooking({
    required Court court,
    required DateTime startUtc,
    required DateTime endUtc,
    String? promotionCode,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to review this booking.');
    }
    try {
      final response = await _functions.httpsCallable('quoteBooking').call({
        'courtId': court.id,
        'startUtc': startUtc.toIso8601String(),
        'endUtc': endUtc.toIso8601String(),
        if (promotionCode?.trim().isNotEmpty ?? false)
          'promotionCode': promotionCode!.trim().toUpperCase(),
      });
      return Map<String, dynamic>.from(response.data as Map);
    } on FirebaseFunctionsException catch (error) {
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        final durationMinutes = endUtc.difference(startUtc).inMinutes;
        final durationHours = durationMinutes / 60.0;
        final hour = startUtc.toLocal().hour;
        final hourlyRateMinor = court.effectiveHourlyRateMinor(hour);
        final totalMinor = (hourlyRateMinor * durationHours).round();
        return {
          'courtId': court.id,
          'currency': court.currency,
          'subtotalMinor': totalMinor,
          'discountMinor': 0,
          'totalMinor': totalMinor,
          'ratePerHalfHourMinor': (hourlyRateMinor / 2).round(),
          'durationMinutes': durationMinutes,
          'isPeak': court.isPeakHour(hour),
          'paymentMethod': 'cash',
        };
      }
      throw DomainValidationException(
        error.message ?? 'The booking price could not be verified.',
      );
    } catch (error) {
      if (error is DomainValidationException) rethrow;
      if (useFirebaseEmulators) {
        final durationMinutes = endUtc.difference(startUtc).inMinutes;
        final durationHours = durationMinutes / 60.0;
        final hour = startUtc.toLocal().hour;
        final hourlyRateMinor = court.effectiveHourlyRateMinor(hour);
        final totalMinor = (hourlyRateMinor * durationHours).round();
        return {
          'courtId': court.id,
          'currency': court.currency,
          'subtotalMinor': totalMinor,
          'discountMinor': 0,
          'totalMinor': totalMinor,
          'ratePerHalfHourMinor': (hourlyRateMinor / 2).round(),
          'durationMinutes': durationMinutes,
          'isPeak': court.isPeakHour(hour),
          'paymentMethod': 'cash',
        };
      }
      throw const DomainValidationException(
        'The booking price could not be verified. Check your connection.',
      );
    }
  }

  Future<String> createBooking({
    required Court court,
    required bool matchmaking,
    required DateTime startUtc,
    required DateTime endUtc,
    required int playerCapacity,
    String? promotionCode,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to create a booking.');
    }
    if (court.id.isEmpty) {
      throw const DomainValidationException(
        'This court is not available for booking. Select a live court.',
      );
    }
    try {
      final response = await _functions.httpsCallable('createBooking').call({
        'courtId': court.id,
        'startUtc': startUtc.toIso8601String(),
        'endUtc': endUtc.toIso8601String(),
        'matchmaking': matchmaking,
        'playerCapacity': playerCapacity,
        if (promotionCode?.trim().isNotEmpty ?? false)
          'promotionCode': promotionCode!.trim().toUpperCase(),
      });
      final bookingId = (response.data as Map)['bookingId']?.toString();
      if (bookingId == null || bookingId.isEmpty) {
        throw const DomainValidationException(
          'The server returned an invalid booking confirmation.',
        );
      }
      return bookingId;
    } catch (error) {
      if (error is DomainValidationException) rethrow;
      if (error is FirebaseFunctionsException) {
        throw DomainValidationException(
          error.message ?? 'Booking could not be confirmed.',
        );
      }
      throw const DomainValidationException(
        'Booking could not be confirmed. Check your connection and try again.',
      );
    }
  }

  Future<void> cancelBooking(String bookingId, String reason) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to cancel a booking.');
    }
    try {
      await _functions.httpsCallable('transitionBooking').call({
        'bookingId': bookingId,
        'status': 'cancelled',
        'reason': reason.trim(),
      });
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'The booking could not be cancelled.',
      );
    }
  }

  bool _callableUnavailable(FirebaseFunctionsException error) =>
      error.code == 'not-found' ||
      error.code == 'unimplemented' ||
      (error.message ?? '').toLowerCase().contains('not found');

  Future<String> createMatch({
    required String title,
    required String sport,
    required String type,
    required int capacity,
    required String skill,
    Court? court,
    required DateTime startUtc,
    bool externalVenue = false,
    String venueNote = '',
    String communityGroupId = '',
    String activityDistance = '',
    String activityNotes = '',
    double? activityLatitude,
    double? activityLongitude,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to create a match.');
    }
    if (externalVenue) {
      final openAirActivity =
          sport.toLowerCase() == 'cycling' || sport.toLowerCase() == 'running';
      if (!openAirActivity && !await canCreateExternalMatches()) {
        throw const DomainValidationException(
          'This account is not enabled for external match hosting.',
        );
      }
      if (venueNote.trim().length < 3) {
        throw const DomainValidationException('Add the court or venue note.');
      }
      try {
        final response = await _functions
            .httpsCallable('createExternalMatch')
            .call({
              'title': title,
              'sport': sport,
              'type': type,
              'capacity': capacity,
              'skill': skill,
              'startUtc': startUtc.toUtc().toIso8601String(),
              'venueNote': venueNote.trim(),
              if (activityDistance.trim().isNotEmpty)
                'activityDistance': activityDistance.trim(),
              if (activityNotes.trim().isNotEmpty)
                'activityNotes': activityNotes.trim(),
              'latitude': activityLatitude,
              'longitude': activityLongitude,
              if (communityGroupId.isNotEmpty)
                'communityGroupId': communityGroupId,
            });
        return (response.data as Map)['matchId'].toString();
      } on FirebaseFunctionsException catch (error) {
        throw DomainValidationException(
          error.message ?? 'The match could not be created.',
        );
      }
    }
    if (court == null) {
      throw const DomainValidationException('Choose an available court.');
    }
    try {
      final response = await _functions.httpsCallable('createMatch').call({
        'title': title,
        'sport': sport,
        'type': type,
        'skill': skill,
        'capacity': capacity,
        'courtId': court.id,
        'startUtc': startUtc.toUtc().toIso8601String(),
      });
      return (response.data as Map)['matchId'].toString();
    } catch (error) {
      if (error is FirebaseFunctionsException) {
        throw DomainValidationException(
          error.message ?? 'The match could not be created.',
        );
      }
      rethrow;
    }
  }

  Future<Set<String>> availableCourtIds({
    required String sport,
    required DateTime startUtc,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return const {};
    try {
      final response = await _functions
          .httpsCallable('listAvailableCourts')
          .call({
            'sport': sport,
            'startUtc': startUtc.toUtc().toIso8601String(),
          });
      return Set<String>.from(
        (response.data as Map)['courtIds'] as List? ?? const [],
      );
    } on FirebaseFunctionsException catch (error) {
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        final start = startUtc.toUtc();
        final end = start.add(const Duration(hours: 1));
        final courts = await _db
            .collection('courts')
            .where('active', isEqualTo: true)
            .where('sport', isEqualTo: sport)
            .get();
        final locks = await _db.collection('bookingLocks').get();
        return courts.docs
            .where((court) {
              return !locks.docs.any((lock) {
                final data = lock.data();
                if (data['courtId'] != court.id) return false;
                final lockStart = (data['startUtc'] as Timestamp?)
                    ?.toDate()
                    .toUtc();
                final lockEnd = (data['endUtc'] as Timestamp?)
                    ?.toDate()
                    .toUtc();
                return lockStart != null &&
                    lockEnd != null &&
                    start.isBefore(lockEnd) &&
                    end.isAfter(lockStart);
              });
            })
            .map((court) => court.id)
            .toSet();
      }
      throw DomainValidationException(
        error.message ?? 'Court availability could not be loaded.',
      );
    }
  }

  Future<Set<int>> unavailableCourtSlotStarts({
    required String courtId,
    required DateTime rangeStartUtc,
    required DateTime rangeEndUtc,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException(
        'Sign in to check court availability.',
      );
    }
    try {
      final response = await _functions
          .httpsCallable('listCourtUnavailableSlots')
          .call({
            'courtId': courtId,
            'rangeStartUtc': rangeStartUtc.toUtc().toIso8601String(),
            'rangeEndUtc': rangeEndUtc.toUtc().toIso8601String(),
          });
      final values = (response.data as Map)['unavailableStartUtc'] as List?;
      return {
        for (final value in values ?? const [])
          DateTime.parse(value.toString()).toUtc().millisecondsSinceEpoch,
      };
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'Court availability could not be loaded.',
      );
    }
  }

  Future<void> joinExistingMatch(String matchId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to join a match.');
    }
    try {
      await _functions.httpsCallable('joinMatch').call({'matchId': matchId});
    } on FirebaseFunctionsException catch (error) {
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        final profile = (await _users.doc(user.uid).get()).data() ?? const {};
        final name = (profile['displayName'] ?? user.displayName ?? 'Player')
            .toString();
        await _db.runTransaction((transaction) async {
          final ref = _matches.doc(matchId);
          final snap = await transaction.get(ref);
          final data = snap.data();
          if (data == null || data['status'] != 'open') {
            throw const DomainValidationException('Match is not open.');
          }
          final players = List<String>.from(
            data['players'] as List? ?? const [],
          );
          if (players.contains(user.uid)) {
            throw const DomainValidationException(
              'You already joined this match.',
            );
          }
          final capacity = (data['capacity'] as num?)?.toInt() ?? 0;
          if (players.length >= capacity) {
            throw const DomainValidationException('Match is full.');
          }
          transaction.update(ref, {
            'players': FieldValue.arrayUnion([user.uid]),
            'playerNames': FieldValue.arrayUnion([name]),
            'neededPlayers': FieldValue.increment(-1),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
        return;
      }
      throw DomainValidationException(
        error.message ?? 'Could not join this match.',
      );
    }
  }

  Future<void> leaveExistingMatch(String matchId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to leave a match.');
    }
    try {
      await _functions.httpsCallable('leaveMatch').call({'matchId': matchId});
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'Could not leave this match.',
      );
    }
  }

  Future<Map<String, dynamic>> redeemOffer(String offerId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException(
        'Create an account or sign in to redeem rewards.',
      );
    }
    try {
      final result = await _functions.httpsCallable('redeemOffer').call({
        'offerId': offerId,
      });
      return Map<String, dynamic>.from(result.data as Map);
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'Could not redeem this offer.',
      );
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> pointsLedger() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _users
        .doc(uid)
        .collection('pointsLedger')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> friendships() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('friendships')
        .where('members', arrayContains: uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> publicPlayers() => _db
      .collection('publicProfiles')
      .orderBy('xp', descending: true)
      .limit(50)
      .snapshots();

  Future<void> sendFriendRequest(String playerId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous || playerId == user.uid) {
      throw const DomainValidationException('Choose another player.');
    }
    final members = [user.uid, playerId]..sort();
    final ref = _db.collection('friendships').doc(members.join('_'));
    try {
      // Refresh the Firebase session before invoking the callable. The SDK
      // attaches this ID token automatically; a refresh avoids an expired
      // cached token producing a misleading Unauthenticated response.
      final idToken = await user.getIdToken(true);
      if (idToken == null || idToken.isEmpty) {
        throw const DomainValidationException(
          'Your sign-in session could not be refreshed. Sign in again and retry.',
        );
      }
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw const DomainValidationException(
          'Your signed-in account changed. Reopen Friends and try again.',
        );
      }
      if (!kDebugMode &&
          !useFirebaseEmulators &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final appCheckToken = await FirebaseAppCheck.instance.getToken(true);
        if (appCheckToken == null || appCheckToken.isEmpty) {
          throw const DomainValidationException(
            'PlayUp could not verify this app session. Update the app and try again.',
          );
        }
      }
      await _functions.httpsCallable('sendFriendRequest').call({
        'playerId': playerId,
      });
    } on FirebaseFunctionsException catch (error) {
      if (error.code == 'unauthenticated') {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null && !currentUser.isAnonymous) {
          await currentUser.getIdToken(true);
          await _functions.httpsCallable('sendFriendRequest').call({
            'playerId': playerId,
          });
          return;
        }
      }
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        await ref.set({
          'members': members,
          'requestedBy': user.uid,
          'requestedTo': playerId,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      throw DomainValidationException(
        error.message ?? 'Friend request could not be sent.',
      );
    }
  }

  Future<void> respondFriendRequest(String friendshipId, bool accept) async {
    try {
      await _functions.httpsCallable('respondFriendRequest').call({
        'friendshipId': friendshipId,
        'accept': accept,
      });
    } on FirebaseFunctionsException catch (error) {
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        await _db.collection('friendships').doc(friendshipId).update({
          'status': accept ? 'accepted' : 'declined',
          'respondedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      throw DomainValidationException(
        error.message ?? 'Friend request could not be updated.',
      );
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> matchMessages(String matchId) =>
      _matches
          .doc(matchId)
          .collection('messages')
          .orderBy('createdAt')
          .limitToLast(200)
          .snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> match(String matchId) =>
      _matches.doc(matchId).snapshots();

  Stream<Map<String, Map<String, dynamic>>> blockedMatchParticipants() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || FirebaseAuth.instance.currentUser?.isAnonymous == true) {
      return Stream.value(const <String, Map<String, dynamic>>{});
    }
    return _userBlocks
        .where('participantIds', arrayContains: uid)
        .snapshots()
        .map(
          (snapshot) => {
            for (final doc in snapshot.docs)
              if ((doc.data()['participantIds'] as List?)
                      ?.whereType<String>()
                      .any((id) => id != uid) ==
                  true)
                (doc.data()['participantIds'] as List)
                    .whereType<String>()
                    .firstWhere((id) => id != uid): doc
                    .data(),
          },
        );
  }

  Future<void> blockMatchParticipant(String userId) async {
    try {
      await _functions.httpsCallable('blockUser').call({'userId': userId});
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'This player could not be blocked.',
      );
    }
  }

  Future<void> unblockMatchParticipant(String userId) async {
    try {
      await _functions.httpsCallable('unblockUser').call({'userId': userId});
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'This player could not be unblocked.',
      );
    }
  }

  Future<void> sendMatchMessage(String matchId, String body) async {
    try {
      await _functions.httpsCallable('sendMatchMessage').call({
        'matchId': matchId,
        'body': body,
      });
    } on FirebaseFunctionsException catch (error) {
      throw DomainValidationException(
        error.message ?? 'Message could not be sent.',
      );
    }
  }

  Future<String> createBookingInvite(String bookingId) async {
    try {
      final result = await _functions.httpsCallable('createBookingInvite').call(
        {'bookingId': bookingId},
      );
      final data = Map<String, dynamic>.from(result.data as Map);
      final token = data['token']?.toString().trim() ?? '';
      if (token.isEmpty) {
        throw const DomainValidationException(
          'The booking invite did not include a valid link token.',
        );
      }
      return 'https://play-up.fit/join/booking/$token';
    } on FirebaseFunctionsException catch (error) {
      if (useFirebaseEmulators && _callableUnavailable(error)) {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null || user.isAnonymous) {
          throw const DomainValidationException(
            'Sign in to invite your friends.',
          );
        }
        final booking = await _bookings.doc(bookingId).get();
        final data = booking.data();
        if (data == null || data['userId'] != user.uid) {
          throw const DomainValidationException(
            'Only the booking owner can invite players.',
          );
        }
        final token = const Uuid().v4().replaceAll('-', '');
        await _db.collection('bookingInvites').doc(token).set({
          'token': token,
          'bookingId': bookingId,
          'createdBy': user.uid,
          'academyId': data['academyId'],
          'active': true,
          'uses': 0,
          'maxUses': ((data['playerCapacity'] as num?)?.toInt() ?? 20) - 1,
          'expiresAt': data['endUtc'],
          'createdAt': FieldValue.serverTimestamp(),
        });
        return 'https://play-up.fit/join/booking/$token';
      }
      throw DomainValidationException(
        error.message ?? 'Invite link could not be created.',
      );
    }
  }

  Future<void> joinBookingInvite(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException('Sign in to join this booking.');
    }
    try {
      await _functions.httpsCallable('joinBookingInvite').call({
        'token': token,
      });
      return;
    } on FirebaseFunctionsException catch (error) {
      if (!useFirebaseEmulators || !_callableUnavailable(error)) {
        throw DomainValidationException(
          error.message ?? 'Could not join this booking.',
        );
      }
    }
    final inviteRef = _db.collection('bookingInvites').doc(token);
    await _db.runTransaction((transaction) async {
      final invite = (await transaction.get(inviteRef)).data();
      if (invite == null || invite['active'] != true) {
        throw const DomainValidationException('Invite link is invalid.');
      }
      final bookingRef = _bookings.doc(invite['bookingId'].toString());
      final booking = (await transaction.get(bookingRef)).data();
      if (booking == null ||
          const ['cancelled', 'completed'].contains(booking['status'])) {
        throw const DomainValidationException('Booking is unavailable.');
      }
      final participants = List<String>.from(
        booking['participants'] ?? const <String>[],
      );
      if (participants.contains(user.uid)) {
        throw const DomainValidationException(
          'You already joined this booking.',
        );
      }
      final capacity = (booking['playerCapacity'] as num?)?.toInt() ?? 20;
      if (participants.length >= capacity) {
        throw const DomainValidationException('Booking is full.');
      }
      transaction.update(bookingRef, {
        'participants': FieldValue.arrayUnion([user.uid]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(inviteRef, {
        'uses': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(_db.collection('notifications').doc(), {
        'userId': user.uid,
        'type': 'bookingReminder',
        'title': 'Upcoming booking reminder',
        'body':
            '${booking['courtName'] ?? 'Court'} at ${DateFormat('EEE, d MMM - h:mm a').format((booking['startUtc'] as Timestamp).toDate().toLocal())}',
        'bookingId': bookingRef.id,
        'startUtc': booking['startUtc'],
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> submitMatchScore({
    required String matchId,
    required int teamAScore,
    required int teamBScore,
    List<String> sets = const [],
  }) async {
    try {
      await _functions.httpsCallable('submitMatchScore').call({
        'matchId': matchId,
        'teamAScore': teamAScore,
        'teamBScore': teamBScore,
        'sets': sets,
      });
    } on FirebaseFunctionsException catch (e) {
      if (useFirebaseEmulators && _callableUnavailable(e)) {
        await _db.collection('matches').doc(matchId).update({
          'score': {
            'teamAScore': teamAScore,
            'teamBScore': teamBScore,
            'sets': sets,
          },
          'scoreSubmittedBy': FirebaseAuth.instance.currentUser?.uid,
          'scoreStatus': 'pendingConfirmation',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      throw DomainValidationException(
        e.message ?? 'Could not submit match score.',
      );
    }
  }

  Future<void> confirmMatchScore({
    required String matchId,
    required bool accept,
  }) async {
    try {
      await _functions.httpsCallable('confirmMatchScore').call({
        'matchId': matchId,
        'accept': accept,
      });
    } on FirebaseFunctionsException catch (e) {
      if (useFirebaseEmulators && _callableUnavailable(e)) {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (accept) {
          await _db.collection('matches').doc(matchId).update({
            'scoreStatus': 'confirmed',
            'scoreConfirmedBy': uid,
            'status': 'completed',
            'completedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          await _db.collection('matches').doc(matchId).update({
            'scoreStatus': 'disputed',
            'scoreDisputedBy': uid,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        return;
      }
      throw DomainValidationException(
        e.message ?? 'Could not confirm match score.',
      );
    }
  }

  Future<void> updateCashSplitStatus({
    required String bookingId,
    required String playerId,
    required bool paid,
  }) async {
    try {
      await _functions.httpsCallable('updateCashSplitStatus').call({
        'bookingId': bookingId,
        'playerId': playerId,
        'paid': paid,
      });
    } on FirebaseFunctionsException catch (e) {
      throw DomainValidationException(
        e.message ?? 'Could not update cash status.',
      );
    } catch (_) {
      rethrow;
    }
  }

  Future<void> submitSupportTicket(String category, String message) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const DomainValidationException(
        'Sign in before contacting support.',
      );
    }
    await _supportTickets.add({
      'userId': user.uid,
      'category': category,
      'message': message.trim(),
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> submitRating(
    int rating,
    List<String> tags,
    String comment,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      await _db.collection('reviews').add({
        'userId': user?.uid,
        'rating': rating,
        'tags': tags,
        'comment': comment,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      throw DomainValidationException('Rating could not be submitted: $error');
    }
  }

  Stream<bool> isFavorite(String courtId) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || courtId.isEmpty) return Stream.value(false);
    return _users
        .doc(uid)
        .collection('favorites')
        .doc(courtId)
        .snapshots()
        .map((snapshot) => snapshot.exists);
  }

  Future<void> toggleFavorite(Court court, bool favorite) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw const DomainValidationException('Sign in to save favorite courts.');
    }
    if (court.id.isEmpty) {
      throw const DomainValidationException('This court cannot be saved yet.');
    }
    final ref = _users.doc(uid).collection('favorites').doc(court.id);
    if (favorite) {
      await ref.set({
        'courtId': court.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }
}

class Court {
  const Court({
    required this.name,
    required this.subtitle,
    required this.rating,
    required this.distance,
    required this.price,
    required this.gradient,
    required this.icon,
    this.imageUrl = '',
    this.imageUrls = const [],
    this.id = '',
    this.latitude,
    this.longitude,
    this.academyId = '',
    this.sport = 'Sport',
    this.currency = 'JOD',
    this.basePriceMinor = 0,
    this.address = '',
    this.description = '',
    this.phone = '',
    this.email = '',
    this.bookable = true,
    this.active = true,
    this.openingHour = 6,
    this.closingHour = 23,
    this.peakPriceMinor,
    this.peakHourStart,
    this.peakHourEnd,
  });

  final String name;
  final String subtitle;
  final String rating;
  final String distance;
  final String price;
  final List<Color> gradient;
  final IconData icon;
  final String imageUrl;
  final List<String> imageUrls;
  final String id;
  final double? latitude;
  final double? longitude;
  final String academyId;
  final String sport;
  final String currency;
  final int basePriceMinor;
  final String address;
  final String description;
  final String phone;
  final String email;
  final bool bookable;
  final bool active;
  final int openingHour;
  final int closingHour;
  final int? peakPriceMinor;
  final int? peakHourStart;
  final int? peakHourEnd;

  List<String> get galleryImages {
    final images = <String>{};
    if (imageUrl.trim().isNotEmpty) images.add(imageUrl.trim());
    images.addAll(imageUrls.where((url) => url.trim().isNotEmpty));
    return images.toList(growable: false);
  }

  bool get hasPeakPricing =>
      peakPriceMinor != null &&
      peakHourStart != null &&
      peakHourEnd != null &&
      peakPriceMinor! > 0;

  bool isPeakHour(int hour) =>
      hasPeakPricing && hour >= peakHourStart! && hour < peakHourEnd!;

  int effectiveHourlyRateMinor(int hour) =>
      isPeakHour(hour) ? peakPriceMinor! : basePriceMinor;

  double? distanceKmFrom(AppLocation? location) =>
      location == null || !realPlace(latitude, longitude)
      ? null
      : location.kmTo(latitude!, longitude!);

  bool isOpenAt(DateTime localTime) =>
      active && localTime.hour >= openingHour && localTime.hour < closingHour;
}

class StartupErrorScreen extends StatelessWidget {
  const StartupErrorScreen({super.key, this.onRetry});

  /// What to try again when the app itself could not start.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    CupertinoIcons.exclamationmark_triangle,
                    size: 48,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'PlayUp could not start',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Check your connection and try again. Your account data has not been changed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    label: 'Try Again',
                    onPressed:
                        onRetry ??
                        () => Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const AuthGate()),
                          (route) => false,
                        ),
                  ),
                  if (onRetry == null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => SocialAuth.signOutEverywhere(),
                      child: const Text('Sign out'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.signUp = false});
  final bool signUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  late bool _isSignUp = widget.signUp;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  final _ball = GlobalKey<BallState>();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Client-side validation before hitting the network.
    final email = _email.text.trim();
    if (_isSignUp && _name.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    if (_password.text.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      UserCredential credential;
      if (_isSignUp) {
        credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        await credential.user?.updateDisplayName(_name.text.trim());
      } else {
        credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      final user = credential.user;
      if (user != null) {
        await AppRepository.instance.ensureUserProfile(user);
      }
      if (!mounted) return;
      if (_isSignUp) {
        if (user != null) {
          // Account creation is already committed at this point. A temporary
          // verification-email outage must not make signup look unsuccessful
          // or leave the user on a form they can no longer submit.
          _emailVerificationNotice.value = null;
          try {
            await sendVerificationEmail();
            _emailVerificationNotice.value =
                'A verification email was sent to ${user.email ?? 'your email address'}.';
          } catch (_) {
            // EmailVerificationScreen provides a retry action after AuthGate
            // observes this newly authenticated, unverified account.
            _emailVerificationNotice.value =
                'Your account is ready, but we couldn’t send the verification email. Tap Resend below to try again.';
          }
        }
        if (!mounted) return;
        if (user != null) await _finishSignIn(context, user);
      } else {
        if (user != null) await _finishSignIn(context, user);
      }
    } on FirebaseAuthException catch (error) {
      setState(() => _error = friendlyAuthError(error));
    } catch (error) {
      setState(() => _error = friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Iterable<String> hints,
    TextInputType? keyboard,
    bool secret = false,
  }) => TextField(
    controller: controller,
    onChanged: (_) {
      _ball.currentState?.push(const Offset(1.6, .5));
      if (_error != null) setState(() => _error = null);
    },
    obscureText: secret && _obscurePassword,
    keyboardType: keyboard,
    autofillHints: hints,
    autocorrect: false,
    enableSuggestions: !secret,
    textCapitalization: keyboard == null && !secret
        ? TextCapitalization.words
        : TextCapitalization.none,
    textInputAction: secret ? TextInputAction.done : TextInputAction.next,
    onSubmitted: secret && !_loading ? (_) => _submit() : null,
    decoration: InputDecoration(
      labelText: tr(label),
      prefixIcon: Icon(icon),
      suffixIcon: secret
          ? IconButton(
              tooltip: tr(_obscurePassword ? 'Show password' : 'Hide password'),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            )
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AutofillGroup(
      child: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.raised,
                  ),
                  tooltip: tr('Back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const Spacer(),
                const LanguageButton(),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: Align(
                        key: ValueKey(_isSignUp),
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          _isSignUp ? 'Join the game.' : 'Good to see you.',
                          style: display(
                            35,
                            weight: FontWeight.w800,
                          ).copyWith(height: 1.06),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Rolls with every letter, and shakes its head at a mistake.
                TweenAnimationBuilder(
                  key: ValueKey('shake $_error'),
                  tween: Tween(begin: _error == null ? 0.0 : 1.0, end: 0.0),
                  duration: const Duration(milliseconds: 520),
                  builder: (_, value, child) => Transform.translate(
                    offset: Offset(math.sin(value * 21) * value * 14, 0),
                    child: child,
                  ),
                  child: Ball(
                    key: _ball,
                    sport: 'Basketball',
                    size: 108,
                    touch: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            SegmentBar(
              labels: const ['Sign in', 'New account'],
              index: _isSignUp ? 1 : 0,
              onChanged: (i) => setState(() {
                _isSignUp = i == 1;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _isSignUp
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _field(
                        controller: _name,
                        label: 'Full name',
                        icon: Icons.person_outline_rounded,
                        hints: const [AutofillHints.name],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            _field(
              controller: _email,
              label: 'Email',
              icon: Icons.mail_outline_rounded,
              hints: const [AutofillHints.email],
              keyboard: TextInputType.emailAddress,
            ),
            const SizedBox(height: 10),
            _field(
              controller: _password,
              label: 'Password',
              icon: Icons.lock_outline_rounded,
              hints: [
                _isSignUp ? AutofillHints.newPassword : AutofillHints.password,
              ],
              secret: true,
            ),
            if (_isSignUp)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: ListenableBuilder(
                  listenable: _password,
                  builder: (_, _) {
                    final good = _password.text.length >= 8;
                    return Row(
                      children: [
                        Icon(
                          good
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 17,
                          color: good ? AppColors.ink : AppColors.muted,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'At least 8 characters',
                          style: TextStyle(
                            color: good ? AppColors.ink : AppColors.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              )
            else
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => openPage(
                    context,
                    ForgotPasswordScreen(initialEmail: _email.text.trim()),
                  ),
                  child: const Text('Forgot password?'),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Semantics(liveRegion: true, child: ErrorBanner(message: _error!)),
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              label: _isSignUp ? 'Create account' : 'Sign in',
              busy: _loading,
              onPressed: _submit,
            ),
            if (SocialAuth.appleAvailable || SocialAuth.googleAvailable) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('or', style: TextStyle(color: AppColors.muted)),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 12),
              const ProviderButtons(),
            ],
            if (_isSignUp) ...[
              const SizedBox(height: 16),
              Text(
                'By creating an account you accept our terms and privacy policy.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        openLink(context, Uri.parse(termsOfServiceUrl)),
                    child: const Text('Terms'),
                  ),
                  TextButton(
                    onPressed: () =>
                        openLink(context, Uri.parse(privacyPolicyUrl)),
                    child: const Text('Privacy'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Apple and Google, the ways in that need no typing. On the first page the
/// email is the last of them.
class ProviderButtons extends StatefulWidget {
  const ProviderButtons({super.key, this.first = false, this.email});
  final bool first;
  final VoidCallback? email;

  @override
  State<ProviderButtons> createState() => _ProviderButtonsState();
}

class _ProviderButtonsState extends State<ProviderButtons> {
  String? _busy;
  String? _error;

  Future<void> _enter(
    String name,
    Future<UserCredential> Function() provider,
  ) async {
    setState(() {
      _busy = name;
      _error = null;
    });
    try {
      final user = (await provider()).user;
      if (user != null) {
        await AppRepository.instance.ensureUserProfile(user);
        if (mounted) await _finishSignIn(context, user);
      }
    } catch (error) {
      final message = friendlyAuthError(error);
      // Closing Apple's or Google's own window is not a mistake.
      if (mounted && message != 'Sign-in was cancelled.') {
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ways = <(String, Widget, VoidCallback)>[
      if (SocialAuth.appleAvailable)
        (
          'Continue with Apple',
          const Icon(Icons.apple, size: 23),
          () => _enter('Continue with Apple', SocialAuth.apple),
        ),
      if (SocialAuth.googleAvailable)
        (
          'Continue with Google',
          Image.asset('assets/images/google_g.png', width: 20, height: 20),
          () => _enter('Continue with Google', SocialAuth.google),
        ),
      if (widget.email != null)
        (
          'Continue with email',
          const Icon(Icons.mail_outline_rounded, size: 20),
          widget.email!,
        ),
    ];
    return Column(
      children: [
        if (_error != null) ...[
          ErrorBanner(message: _error!),
          const SizedBox(height: 10),
        ],
        for (final (i, (label, icon, go)) in ways.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          ProviderButton(
            label: label,
            leading: icon,
            strong: widget.first && i == 0,
            busy: _busy == label,
            onTap: _busy == null ? go : null,
          ),
        ],
      ],
    );
  }
}

/// Our own email first; Firebase's plain one when our server cannot answer, so
/// nobody is locked out of a new account.
Future<void> sendVerificationEmail() async {
  try {
    await FirebaseFunctions.instanceFor(region: 'me-central1')
        .httpsCallable('sendPlayUpEmailVerification')
        .call()
        .timeout(const Duration(seconds: 12));
  } catch (_) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) rethrow;
    await user.sendEmailVerification();
  }
}

final _emailVerificationNotice = ValueNotifier<String?>(null);

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  bool _checking = false;
  bool _sending = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _emailVerificationNotice.addListener(_syncNotice);
    _message = _emailVerificationNotice.value;
  }

  void _syncNotice() {
    if (mounted) setState(() => _message = _emailVerificationNotice.value);
  }

  @override
  void dispose() {
    _emailVerificationNotice.removeListener(_syncNotice);
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _message = null;
    });
    try {
      await FirebaseAuth.instance.currentUser?.reload();
      final user = FirebaseAuth.instance.currentUser;
      if (user?.emailVerified == true && mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthGate()),
          (route) => false,
        );
        return;
      }
      setState(
        () => _message =
            'Your email is not verified yet. Open the link in your inbox, then try again.',
      );
    } on FirebaseAuthException catch (error) {
      setState(() => _message = friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      await sendVerificationEmail();
      _emailVerificationNotice.value = 'A new verification email was sent.';
    } on FirebaseAuthException catch (error) {
      setState(() => _message = friendlyAuthError(error));
    } catch (_) {
      setState(
        () => _message =
            'We couldn’t send the email. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PlayUpMark(size: 48),
          const SizedBox(height: 32),
          const Text(
            'Verify your email',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(
            'Verify the account for ${FirebaseAuth.instance.currentUser?.email ?? 'your email address'}. If the message hasn’t arrived, request another below.',
            style: TextStyle(
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_message!),
              ),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(
            label: _checking ? 'Checking...' : 'I verified my email',
            onPressed: _checking ? () {} : _check,
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: _sending ? 'Sending...' : 'Resend verification email',
            onPressed: _sending ? () {} : _resend,
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _checking || _sending
                ? null
                : () => SocialAuth.signOutEverywhere(),
            child: const Text('Use a different account'),
          ),
        ],
      ),
    ),
  );
}

class RequiredPasswordChangeScreen extends StatefulWidget {
  const RequiredPasswordChangeScreen({super.key});

  @override
  State<RequiredPasswordChangeScreen> createState() =>
      _RequiredPasswordChangeScreenState();
}

class _RequiredPasswordChangeScreenState
    extends State<RequiredPasswordChangeScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_password.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser!;
      await user.updatePassword(_password.text);
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'mustChangePassword': false,
        'passwordChangedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } on FirebaseAuthException catch (error) {
      setState(() => _error = friendlyAuthError(error));
    } catch (_) {
      setState(() => _error = 'Password could not be changed. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PlayUpMark(size: 48),
          const SizedBox(height: 32),
          const Text(
            'Choose your password',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Replace the temporary password before continuing.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          AppTextField(
            controller: _password,
            label: 'New password',
            icon: CupertinoIcons.lock,
            obscureText: true,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _confirm,
            label: 'Confirm password',
            icon: CupertinoIcons.lock_shield,
            obscureText: true,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBanner(message: _error!),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            label: _loading ? 'Saving...' : 'Set password',
            onPressed: _loading ? () {} : _save,
          ),
        ],
      ),
    ),
  );
}

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  BookingView _view = BookingView.upcoming;

  Stream<List<Map<String, dynamic>>> _bookingsStream() async* {
    yield* AppRepository.instance.myBookingParticipation().map(
      (snapshot) => snapshot.docs
          .map((document) => {...document.data(), 'id': document.id})
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'My Bookings',
              onBack: widget.embedded
                  ? null
                  : () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 8),
            if (FirebaseAuth.instance.currentUser?.isAnonymous != false) ...[
              const SizedBox(height: 18),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sign in to view your bookings.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    SecondaryButton(
                      label: 'Sign in',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AuthScreen()),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              SegmentBar(
                labels: const ['Upcoming', 'Past', 'Cancelled'],
                index: BookingView.values.indexOf(_view),
                onChanged: (i) => setState(() => _view = BookingView.values[i]),
              ),
              const SizedBox(height: 18),
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _bookingsStream(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ErrorBanner(
                          message:
                              'Bookings could not load. Check your connection and try again.',
                        ),
                        const SizedBox(height: 10),
                        SecondaryButton(
                          label: 'Retry',
                          onPressed: () => setState(() {}),
                        ),
                      ],
                    );
                  }
                  final now = DateTime.now();
                  final source =
                      snapshot.data ?? const <Map<String, dynamic>>[];
                  final docs =
                      source.where((data) {
                        return bookingViewFor(
                              status: data['status']?.toString() ?? '',
                              end: (data['endUtc'] as Timestamp?)?.toDate(),
                              now: now,
                            ) ==
                            _view;
                      }).toList()..sort((a, b) {
                        final first =
                            (a['startUtc'] as Timestamp?)?.toDate() ?? now;
                        final second =
                            (b['startUtc'] as Timestamp?)?.toDate() ?? now;
                        return _view == BookingView.upcoming
                            ? first.compareTo(second)
                            : second.compareTo(first);
                      });
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      source.isEmpty) {
                    return const Center(child: CupertinoActivityIndicator());
                  }
                  if (docs.isEmpty) {
                    return EmptyState(
                      icon: CupertinoIcons.calendar,
                      title: 'No ${_view.name} bookings',
                      message: 'Book a court and it will appear here.',
                      action: 'Book a Court',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const Scaffold(body: BookScreen()),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    physics: const NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    itemCount: docs.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final data = docs[index];
                      final court = Court(
                        id: (data['courtId'] ?? '').toString(),
                        academyId: (data['academyId'] ?? '').toString(),
                        name: (data['courtName'] ?? 'Court').toString(),
                        subtitle: (data['sport'] ?? 'Sports court').toString(),
                        sport: (data['sport'] ?? 'Sport').toString(),
                        rating: '—',
                        distance: '',
                        price:
                            '${data['currency'] ?? 'JOD'} ${(((data['totalMinor'] as num?)?.toInt() ?? 0) / 100).toStringAsFixed(2)}',
                        currency: (data['currency'] ?? 'JOD').toString(),
                        basePriceMinor:
                            (data['totalMinor'] as num?)?.toInt() ?? 0,
                        gradient: const [Color(0xFF102A43), Color(0xFF1F7A8C)],
                        icon: CupertinoIcons.sportscourt,
                      );
                      return GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => BookingDetailsScreen(
                              bookingId: (data['id'] ?? '').toString(),
                              booking: data,
                              court: court,
                            ),
                          ),
                        ),
                        child: BookingTile(data: data),
                      );
                    },
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SuggestVenueScreen extends StatefulWidget {
  const SuggestVenueScreen({super.key});

  @override
  State<SuggestVenueScreen> createState() => _SuggestVenueScreenState();
}

class _SuggestVenueScreenState extends State<SuggestVenueScreen> {
  final _venueName = TextEditingController();
  final _venuePhone = TextEditingController();
  final _contactName = TextEditingController();
  final _mobile = TextEditingController();
  final _area = TextEditingController();
  final Set<String> _sports = {'Football'};
  static const _cities = [
    'Amman',
    'Irbid',
    'Zarqa',
    'Aqaba',
    'Madaba',
    'Salt',
    'Other',
  ];
  static const _sportIcons = <String, IconData>{
    'Football': Icons.sports_soccer_rounded,
    'Padel': Icons.sports_tennis_rounded,
    'Padbol': Icons.sports_handball_rounded,
  };
  bool _isOwner = false;
  bool _submitting = false;
  int _ownerStep = 0;
  String? _city;

  @override
  void dispose() {
    _venueName.dispose();
    _venuePhone.dispose();
    _contactName.dispose();
    _mobile.dispose();
    _area.dispose();
    super.dispose();
  }

  Future<void> _paste(TextEditingController controller) async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final value = clip?.text?.trim();
    if (value != null && value.isNotEmpty) {
      controller.text = value;
      controller.selection = TextSelection.collapsed(offset: value.length);
    }
  }

  Future<void> _continueOwnerFlow() async {
    if (_ownerStep == 0 &&
        (_contactName.text.trim().isEmpty || _mobile.text.trim().isEmpty)) {
      _showError(
        'Enter your name and mobile number so the venue team can reach you.',
      );
      return;
    }
    if (_ownerStep == 1 &&
        (_venueName.text.trim().isEmpty || _sports.isEmpty)) {
      _showError('Add the venue name and choose at least one sport.');
      return;
    }
    if (_ownerStep == 2 && (_city == null || _area.text.trim().isEmpty)) {
      _showError('Choose a city and enter the venue area.');
      return;
    }
    if (_ownerStep < 3) {
      setState(() => _ownerStep++);
      return;
    }
    await _submit(isCallback: true);
  }

  Future<void> _submitPlayerSuggestion() async {
    if (_venueName.text.trim().isEmpty ||
        _sports.isEmpty ||
        _city == null ||
        _area.text.trim().isEmpty) {
      _showError(
        'Add the venue name, at least one sport, and its city and area.',
      );
      return;
    }
    await _submit(isCallback: false);
  }

  Future<void> _submit({required bool isCallback}) async {
    setState(() => _submitting = true);
    final details = <String, String>{
      'Venue': _venueName.text.trim(),
      'Sports': _sports.join(', '),
      'Venue phone': _venuePhone.text.trim().isEmpty
          ? 'Not provided'
          : _venuePhone.text.trim(),
      'City': _city ?? '',
      'Area': _area.text.trim(),
      if (isCallback) 'Contact name': _contactName.text.trim(),
      if (isCallback) 'Mobile': _mobile.text.trim(),
    };
    try {
      await AppRepository.instance.submitSupportTicket(
        isCallback ? 'Venue owner callback request' : 'Venue suggestion',
        details.entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('\n'),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isCallback ? 'Callback request sent.' : 'Venue suggestion sent.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      _showError(
        error.toString().replaceFirst('DomainValidationException: ', ''),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _phoneField({
    required String label,
    required TextEditingController controller,
    required String hint,
  }) {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: tr(label),
        hintText: tr(hint),
        prefixIcon: const Icon(CupertinoIcons.phone),
        suffixIcon: TextButton(
          onPressed: () => _paste(controller),
          child: const Text('Paste'),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(courtRadius),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(courtRadius),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
      ),
    );
  }

  Widget _textField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
  }) {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: tr(label),
        hintText: hint == null ? null : tr(hint),
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(courtRadius),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(courtRadius),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
      ),
    );
  }

  Widget _sportPicker() {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final sport in _sportIcons.keys)
          FilterChip(
            avatar: Icon(
              _sportIcons[sport],
              size: 17,
              color: _sports.contains(sport)
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
            ),
            label: Text(sport),
            selected: _sports.contains(sport),
            selectedColor: colors.primaryContainer,
            onSelected: (selected) => setState(() {
              if (selected) {
                _sports.add(sport);
              } else {
                _sports.remove(sport);
              }
            }),
          ),
      ],
    );
  }

  Widget _locationFields() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _city,
          decoration: InputDecoration(
            labelText: tr('City'),
            prefixIcon: const Icon(CupertinoIcons.location),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(courtRadius),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(courtRadius),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
          ),
          items: [
            for (final city in _cities)
              DropdownMenuItem(value: city, child: Text(city)),
          ],
          onChanged: (value) => setState(() => _city = value),
        ),
        const SizedBox(height: 12),
        _textField(
          label: 'Area or neighborhood',
          controller: _area,
          icon: CupertinoIcons.map_pin_ellipse,
          hint: 'e.g. Abdoun',
        ),
      ],
    );
  }

  Widget _ownerStepContent() {
    switch (_ownerStep) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your contact details',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'We will use these details only to follow up about your venue.',
            ),
            const SizedBox(height: 16),
            _textField(
              label: 'Your name',
              controller: _contactName,
              icon: CupertinoIcons.person,
              hint: 'Full name',
            ),
            const SizedBox(height: 12),
            _phoneField(
              label: 'Mobile number',
              controller: _mobile,
              hint: '+962 7X XXX XXXX',
            ),
            const SizedBox(height: 12),
            _phoneField(
              label: 'Venue phone (optional)',
              controller: _venuePhone,
              hint: 'Main line or mobile',
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Venue details',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            _textField(
              label: 'Venue name',
              controller: _venueName,
              icon: CupertinoIcons.sportscourt,
              hint: 'e.g. Downtown Padel Club',
            ),
            const SizedBox(height: 16),
            const Text(
              'Sports available',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _sportPicker(),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Where is the venue?',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Choose a city and add the area so players can find it.',
            ),
            const SizedBox(height: 16),
            _locationFields(),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Review your request',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _venueName.text.trim(),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_sports.join(' · ')),
                  Text('${_area.text.trim()}, ${_city ?? ''}'),
                  Text(
                    'Contact: ${_contactName.text.trim()} · ${_mobile.text.trim()}',
                  ),
                  if (_venuePhone.text.trim().isNotEmpty)
                    Text('Venue phone: ${_venuePhone.text.trim()}'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'The PlayUp team will contact you to discuss adding your venue.',
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Suggest a venue',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 14),
            CardBox(
              padding: const EdgeInsets.all(6),
              radius: 18,
              child: RadioGroup<bool>(
                groupValue: _isOwner,
                onChanged: (value) => setState(() {
                  _isOwner = value ?? false;
                  _ownerStep = 0;
                }),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      value: false,
                      activeColor: AppColors.green,
                      title: Text("I'm a player"),
                    ),
                    RadioListTile<bool>(
                      value: true,
                      activeColor: AppColors.green,
                      title: Text('I own or manage it'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (_isOwner) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Step ${_ownerStep + 1} of 4',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    '${((_ownerStep + 1) * 25)}%',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (_ownerStep + 1) / 4,
                  minHeight: 6,
                  color: colors.primary,
                  backgroundColor: colors.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 18),
              CardBox(radius: 20, child: _ownerStepContent()),
            ] else ...[
              CardBox(
                radius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tell us about the venue',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Help us bring more places to play onto PlayUp.',
                    ),
                    const SizedBox(height: 16),
                    _textField(
                      label: 'Venue name',
                      controller: _venueName,
                      icon: CupertinoIcons.sportscourt,
                      hint: 'e.g. Downtown Padel Club',
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sports',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    _sportPicker(),
                    const SizedBox(height: 14),
                    _phoneField(
                      label: 'Venue phone (optional)',
                      controller: _venuePhone,
                      hint: 'Main line or mobile',
                    ),
                    const SizedBox(height: 14),
                    _locationFields(),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: _submitting
                    ? null
                    : _isOwner
                    ? _continueOwnerFlow
                    : _submitPlayerSuggestion,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(courtRadius),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _isOwner
                            ? (_ownerStep == 3
                                  ? 'Request a callback'
                                  : 'Continue')
                            : 'Send suggestion',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _sendPasswordReset(BuildContext context) async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null || email.isEmpty) {
      await showAdaptiveMessage(
        context,
        title: 'Account security',
        message:
            'This account does not have an email address for password recovery.',
      );
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (context.mounted) {
        await showAdaptiveMessage(
          context,
          title: 'Check your email',
          message: 'We sent a password reset link to $email.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        await showAdaptiveMessage(
          context,
          title: 'Could not send reset link',
          message: friendlyAuthError(error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Settings',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 14),
            Text('Language', style: display(16)),
            const SizedBox(height: 8),
            SegmentBar(
              labels: const ['English', 'عربي'],
              index: AppLang.ar ? 1 : 0,
              onChanged: (i) => AppLang.set(i == 1 ? 'ar' : 'en'),
            ),
            const SizedBox(height: 18),
            Text('Look', style: display(16)),
            const SizedBox(height: 8),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: ThemeController.mode,
              builder: (context, mode, _) => SegmentBar(
                labels: const ['Like my phone', 'White', 'Black'],
                index: ThemeMode.values.indexOf(mode),
                onChanged: (i) => ThemeController.set(ThemeMode.values[i]),
              ),
            ),
            const SizedBox(height: 22),
            for (final (icon, title, open)
                in <(IconData, String, VoidCallback)>[
                  (
                    Icons.notifications_none_rounded,
                    'Notifications',
                    () => openPage(context, const NotificationSettingsScreen()),
                  ),
                  (
                    Icons.visibility_outlined,
                    'Who can see me',
                    () => openPage(context, const PrivacySettingsScreen()),
                  ),
                  (
                    Icons.lock_outline_rounded,
                    'Change password',
                    () => _sendPasswordReset(context),
                  ),
                  (
                    Icons.add_location_alt_outlined,
                    'Suggest a court',
                    () => openPage(context, const SuggestVenueScreen()),
                  ),
                  (
                    Icons.privacy_tip_outlined,
                    'Privacy',
                    () => _openLegal(context, privacyPolicyUrl),
                  ),
                  (
                    Icons.description_outlined,
                    'Terms',
                    () => _openLegal(context, termsOfServiceUrl),
                  ),
                ])
              SettingsTile(icon: icon, title: title, onTap: open),
            const SizedBox(height: 8),
            const CardBox(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: BiometricSettingsTile(),
            ),
            const SizedBox(height: 18),
            SecondaryButton(
              label: 'Sign out',
              icon: Icons.logout_rounded,
              onPressed: () => _signOut(context),
            ),
            Center(
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: error),
                onPressed: () => _confirmDelete(context),
                child: const Text('Delete my account'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Resets the whole navigation stack back to the authenticated app gate.
  void _resetToAuth(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthGate()),
      (route) => false,
    );
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await SocialAuth.signOutEverywhere();
    } catch (_) {
      // Ignore provider sign-out errors; always fall through to auth reset.
    }
    if (context.mounted) _resetToAuth(context);
  }

  Future<void> _openLegal(BuildContext context, String value) async {
    final uri = Uri.tryParse(value);
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This legal page could not be opened.')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your account, profile, preferences, friendships, notifications, and rewards data. Booking records are retained only in anonymized form for operational and financial history.',
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            child: const Text('Delete'),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AppRepository.instance.deleteMyAccount();
      await FirebaseAuth.instance.signOut();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is DomainValidationException
                  ? error.message
                  : 'Your account could not be deleted. Please try again.',
            ),
          ),
        );
      }
      return;
    }
    if (context.mounted) _resetToAuth(context);
  }
}

class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    required this.category,
    this.initialMessage = '',
  });

  final String category;
  final String initialMessage;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _message = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _message.text = widget.initialMessage;
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: widget.category,
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 20),
            const Text(
              'How can we help?',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _message,
              label: 'Describe the issue',
              icon: CupertinoIcons.text_bubble,
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: _submitting ? 'Submitting...' : 'Submit Ticket',
              onPressed: () async {
                if (_submitting) return;
                if (_message.text.trim().length < 10) {
                  setState(
                    () => _error =
                        'Please add at least 10 characters so support can understand the issue.',
                  );
                  return;
                }
                setState(() {
                  _submitting = true;
                  _error = null;
                });
                try {
                  await AppRepository.instance.submitSupportTicket(
                    widget.category,
                    _message.text.trim(),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Support ticket submitted.')),
                  );
                  Navigator.of(context).pop();
                } catch (error) {
                  if (mounted) setState(() => _error = error.toString());
                } finally {
                  if (mounted) setState(() => _submitting = false);
                }
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(message: _error!),
            ],
          ],
        ),
      ),
    );
  }
}

String _sportPreviewImage(Court court) {
  final sport = '${court.sport} ${court.subtitle}'.toLowerCase();
  if (sport.contains('football') || sport.contains('soccer')) {
    return 'asset:assets/images/sports/football_court_ball.png';
  }
  if (sport.contains('volleyball')) {
    return 'asset:assets/images/sports/volleyball_court_ball.png';
  }
  if (sport.contains('basketball') || sport.contains('3x3')) {
    return 'asset:assets/images/sports/basketball_court_ball.png';
  }
  if (sport.contains('padel') || sport.contains('tennis')) {
    return 'asset:assets/images/sports/tennis_court_ball.png';
  }
  // Generic sports imagery shows equipment and courts without stock people.
  return '';
}

String courtImage(Court court) {
  final venueImages = court.galleryImages;
  return venueImages.isNotEmpty ? venueImages.first : _sportPreviewImage(court);
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, this.controller, this.onChanged});

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: tr('Search courts or academies'),
        prefixIcon: const Icon(CupertinoIcons.search),
        suffixIcon: controller?.text.isNotEmpty == true
            ? IconButton(
                tooltip: tr('Clear search'),
                onPressed: () {
                  controller!.clear();
                  onChanged?.call('');
                },
                icon: const Icon(CupertinoIcons.clear_circled_solid),
              )
            : null,
      ),
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.onChanged,
    this.suffixIcon,
    this.autofillHints,
    this.textCapitalization,
    this.textInputAction,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? suffixIcon;
  final Iterable<String>? autofillHints;
  final TextCapitalization? textCapitalization;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;

  // Most call sites don't set these explicitly, so infer sensible OS
  // autofill/keyboard behavior from the field's type and label instead of
  // touching every call site individually.
  Iterable<String>? get _resolvedAutofillHints {
    if (autofillHints != null) return autofillHints;
    if (obscureText) return const [AutofillHints.password];
    if (keyboardType == TextInputType.emailAddress) {
      return const [AutofillHints.email];
    }
    if (keyboardType == TextInputType.phone) {
      return const [AutofillHints.telephoneNumber];
    }
    if (label.toLowerCase().contains('name')) {
      return const [AutofillHints.name];
    }
    return null;
  }

  TextCapitalization get _resolvedCapitalization {
    if (textCapitalization != null) return textCapitalization!;
    if (obscureText || keyboardType == TextInputType.emailAddress) {
      return TextCapitalization.none;
    }
    final lower = label.toLowerCase();
    if (lower.contains('name') ||
        lower.contains('city') ||
        lower.contains('address')) {
      return TextCapitalization.words;
    }
    if (lower.contains('describe') || lower.contains('bio')) {
      return TextCapitalization.sentences;
    }
    return TextCapitalization.none;
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      onChanged: onChanged,
      autofillHints: _resolvedAutofillHints,
      textCapitalization: _resolvedCapitalization,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      minLines: label.contains('Describe') ? 4 : 1,
      maxLines: label.contains('Describe') ? 6 : 1,
      decoration: InputDecoration(
        labelText: tr(label),
        prefixIcon: Icon(icon),
        suffixIcon: suffixIcon,
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(courtRadius),
        border: Border.all(color: AppColors.danger),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: Theme.of(context).colorScheme.error,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class ProviderButton extends StatelessWidget {
  const ProviderButton({
    super.key,
    required this.label,
    required this.leading,
    required this.onTap,
    this.strong = false,
    this.busy = false,
  });

  final String label;
  final Widget leading;
  final VoidCallback? onTap;
  final bool strong;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final face = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 24,
          child: Center(child: busy ? const BallLoader(size: 22) : leading),
        ),
        const SizedBox(width: 10),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    void tap() {
      HapticFeedback.selectionClick();
      onTap?.call();
    }

    const size = Size(double.infinity, 54);
    return Press(
      enabled: onTap != null,
      child: strong
          ? FilledButton(
              style: FilledButton.styleFrom(minimumSize: size),
              onPressed: onTap == null ? null : tap,
              child: face,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: size),
              onPressed: onTap == null ? null : tap,
              child: face,
            ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          leading: Icon(icon, color: AppColors.ink, size: 24),
          title: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: TextStyle(color: AppColors.muted, fontSize: 14),
                ),
          trailing: Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          onTap: onTap,
        ),
      ),
    );
  }
}

class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.light = false,
  });

  final String label;
  final String value;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: light ? Colors.white60 : scheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: light ? Colors.white : scheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.text, this.size = 66});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.gold, width: 3),
        color: AppColors.dark2,
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.gold,
          fontWeight: FontWeight.w800,
          fontSize: size * .34,
        ),
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.dark = true});

  final double value;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        minHeight: 7,
        value: value,
        backgroundColor: dark ? Colors.white12 : AppColors.line,
        color: AppColors.gold,
      ),
    );
  }
}

class AchievementBadge extends StatelessWidget {
  const AchievementBadge({
    super.key,
    required this.icon,
    required this.color,
    this.small = false,
  });

  final IconData icon;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 46.0 : 58.0;
    return Container(
      width: size,
      height: size,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: .15),
        border: Border.all(color: color.withValues(alpha: .5), width: 2),
      ),
      child: Icon(icon, color: color, size: small ? 24 : 30),
    );
  }
}

class DarkGradient extends StatelessWidget {
  const DarkGradient({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF000000), AppColors.dark, Color(0xFF000000)],
        ),
      ),
      child: child,
    );
  }
}
