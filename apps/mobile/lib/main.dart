import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'sections.dart';
import 'track_widgets.dart';
import 'page_motion.dart';
import 'account_settings.dart';
import 'first_password.dart';

import 'submissions.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'device_notifications.dart';
import 'overview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (defaultTargetPlatform == TargetPlatform.iOS)
    unawaited(LiquidGlassHelper.isLiquidGlassSupported());
  runApp(const TrackApp());
}

const blue = trackBlue;

class OtpDigitInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalized = latinDigits(
      newValue.text,
    ).replaceAll(RegExp(r'[^0-9]'), '');
    final text = normalized.length > 6
        ? normalized.substring(0, 6)
        : normalized;
    final rawOffset = newValue.selection.isValid
        ? newValue.selection.extentOffset
        : newValue.text.length;
    final prefix = latinDigits(
      newValue.text.substring(
        0,
        rawOffset.clamp(0, newValue.text.length).toInt(),
      ),
    ).replaceAll(RegExp(r'[^0-9]'), '');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: prefix.length.clamp(0, text.length).toInt(),
      ),
      composing: TextRange.empty,
    );
  }
}

class _OpeningScreen extends StatelessWidget {
  const _OpeningScreen({
    required this.onRetry,
    required this.arabic,
    required this.dark,
    required this.retry,
  });
  final VoidCallback onRetry;
  final bool arabic, dark, retry;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : const Color(0xff353535);
    return Scaffold(
      backgroundColor: dark ? Colors.black : Colors.white,
      body: LayoutBuilder(
        builder: (context, bounds) => Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Welcome To',
                          style: TextStyle(
                            color: foreground,
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 22),
                        SvgPicture.asset(
                          'assets/brand/${dark ? 'logo-dark' : 'logo'}.svg',
                          width: (bounds.maxWidth * .76)
                              .clamp(220.0, 330.0)
                              .toDouble(),
                        ),
                        if (retry)
                          IconButton(
                            tooltip: arabic ? 'إعادة المحاولة' : 'Retry',
                            icon: const Icon(Icons.refresh_rounded),
                            onPressed: onRetry,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: bounds.maxHeight * .24,
              child: const IgnorePointer(
                child: CustomPaint(painter: _OpeningWaves()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpeningWaves extends CustomPainter {
  const _OpeningWaves();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void wave(double start, double crest, Color color) {
      final path = Path()
        ..moveTo(0, h * start)
        ..cubicTo(
          w * .28,
          h * (start - crest),
          w * .54,
          h * (start + crest),
          w,
          h * (start - crest * .45),
        )
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    wave(.29, .27, const Color(0x1834abd7));
    wave(.48, .19, const Color(0x202650a0));
    wave(.68, .14, const Color(0x1634abd7));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

ColorScheme trackColors(bool dark) {
  final neutral = dark ? const Color(0xff303030) : const Color(0xffe8e8e8);
  final surface = dark ? Colors.black : Colors.white;
  final ink = dark ? Colors.white : Colors.black;
  return ColorScheme.fromSeed(
    seedColor: blue,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: blue,
    onPrimary: Colors.white,
    secondary: blue,
    onSecondary: Colors.white,
    inversePrimary: blue,
    onSurface: ink,
    onSurfaceVariant: ink,
    surface: surface,
    surfaceContainerLowest: neutral,
    surfaceContainerLow: neutral,
    surfaceContainer: neutral,
    surfaceContainerHigh: neutral,
    surfaceContainerHighest: neutral,
    outline: neutral,
    outlineVariant: neutral,
    surfaceTint: Colors.transparent,
    secondaryContainer: neutral,
    onSecondaryContainer: ink,
    primaryContainer: neutral,
    onPrimaryContainer: ink,
  );
}

class _TrackScrollBehavior extends MaterialScrollBehavior {
  const _TrackScrollBehavior();

  @override
  TargetPlatform getPlatform(BuildContext context) => TargetPlatform.iOS;
}

class TrackApp extends StatefulWidget {
  const TrackApp({super.key});
  @override
  State<TrackApp> createState() => _TrackAppState();
}

class _TrackAppState extends State<TrackApp> with WidgetsBindingObserver {
  final api = TrackApi();

  late final devicePush = DeviceNotifications(api);
  final pushState = ValueNotifier((enabled: false, busy: false));
  bool get pushEnabled => pushState.value.enabled;
  bool get pushBusy => pushState.value.busy;
  set pushEnabled(bool value) =>
      pushState.value = (enabled: value, busy: pushBusy);
  set pushBusy(bool value) =>
      pushState.value = (enabled: pushEnabled, busy: value);
  bool pushSoundWarningShown = false;
  Future<void> restorePush() async {
    final user = profile?['id'], session = api.session;
    if (!mounted ||
        pushBusy ||
        user == null ||
        profile?['force_password_change'] == true)
      return;
    setState(() => pushBusy = true);
    try {
      final enabled = await api.storage.read(key: 'notify:$user') != '0';
      if (!mounted || session != api.session) return;
      final authorized = enabled && await devicePush.authorized();
      await devicePush.foregroundSound(authorized);
      final soundEnabled = !authorized || await devicePush.soundEnabled();
      if (authorized && devicePush.registered == null) {
        await api.storage.delete(key: 'notifySynced:$user');
        await api.storage.write(key: 'notifyPending:$user', value: '1');
      }
      unawaited(devicePush.sync(user));
      if (mounted && session == api.session) {
        setState(() {
          confirmedPush = pushEnabled = authorized;
        });
        if (enabled && authorized && !soundEnabled && !pushSoundWarningShown) {
          pushSoundWarningShown = true;
          final target = toastContext;
          if (target != null) {
            TrackToast.info(
              target,
              t(
                'فعّل التنبيهات وصوت الإشعارات من إعدادات التطبيق',
                'Enable alerts and notification sounds in app settings',
              ),
              actionLabel: t('الإعدادات', 'Settings'),
              onAction: devicePush.openSettings,
            );
          }
        }
      }
    } catch (e) {
      if (mounted && session == api.session) {
        setState(() {
          pushEnabled = false;
        });
        toastError(e.toString());
      }
    } finally {
      if (mounted) setState(() => pushBusy = false);
    }
  }

  Future<void> pushWrites = Future.value();
  int pushIntent = 0;
  bool? confirmedPush;
  Future<void> togglePush(bool value) {
    final user = profile?['id'], session = api.session;
    if (pushBusy || user == null) return Future.value();
    final intent = ++pushIntent;
    confirmedPush ??= pushEnabled;
    setState(() => pushEnabled = value);
    pushWrites = pushWrites.then((_) async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || session != api.session || intent != pushIntent) return;
      await persistPush(user, session, value, intent);
    });
    return pushWrites;
  }

  Future<void> persistPush(
    String user,
    String? session,
    bool value,
    int intent,
  ) async {
    try {
      await devicePush.setPreference(user, value);
      if (mounted && api.session == session) confirmedPush = value;
    } on NotificationPermissionDenied catch (error) {
      if (mounted && session == api.session && intent == pushIntent) {
        setState(() => pushEnabled = false);
        final target = toastContext;
        if (target != null)
          TrackToast.error(
            target,
            error.soundDisabled
                ? t(
                    'فعّل التنبيهات وصوت الإشعارات من إعدادات التطبيق',
                    'Enable alerts and notification sounds in app settings',
                  )
                : t(
                    'يحتاج التطبيق إلى إذن الإشعارات',
                    'Notification permission is required',
                  ),
            actionLabel: t('الإعدادات', 'Settings'),
            onAction: devicePush.openSettings,
          );
      }
    } catch (e) {
      if (mounted && session == api.session && intent == pushIntent) {
        setState(() => pushEnabled = confirmedPush ?? false);
        toastError(e.toString());
      }
    }
  }

  final homePage = GlobalKey();
  final glassRoutes = GlassRouteObserver();
  final homeRevision = ValueNotifier<int>(0);
  final messenger = GlobalKey<ScaffoldMessengerState>();
  BuildContext? get toastContext =>
      homePage.currentContext ?? messenger.currentContext;
  void toastError(String message) {
    final target = toastContext;
    if (target != null) TrackToast.error(target, message);
  }

  void updateHome(VoidCallback change) {
    setState(change);
    homeRevision.value++;
  }

  StreamSubscription<RemoteMessage>? foregroundMessage;
  String? notifiedRequest;
  StreamSubscription<RemoteMessage>? openedMessage;
  void receiveLink(RemoteMessage message) {
    final id = message.data['requestId'];
    if (id is String && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) && mounted) {
      notifiedRequest = id;
      openPendingLink();
    }
  }

  void openPendingLink() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          locked ||
          profile == null ||
          profile!['force_password_change'] == true)
        return;
      final id = notifiedRequest, ctx = homePage.currentContext;
      if (id == null || ctx == null) return;
      notifiedRequest = null;
      unawaited(openRequestDetail(ctx, api, id));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> listenForLinks() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      if (!mounted) return;
      foregroundMessage = FirebaseMessaging.onMessage.listen((message) async {
        if (locked || profile == null || !pushEnabled) return;
        api.inboxRevision.value++;
        final title = message.notification?.title;
        if (title == null) return;
        if (defaultTargetPlatform == TargetPlatform.android) {
          try {
            await const MethodChannel(
              'online.beyondtrack.app/device',
            ).invokeMethod<void>('foregroundTone');
          } catch (_) {
            // Keep the in-app notification visible if native audio is unavailable.
          }
        }
        final target = toastContext;
        if (target != null)
          TrackToast.info(
            target,
            title,
            actionLabel: t('عرض', 'View'),
            onAction: () => receiveLink(message),
          );
      });
      openedMessage = FirebaseMessaging.onMessageOpenedApp.listen(receiveLink);
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message != null) receiveLink(message);
    } catch (_) {
      /* Login remains available if Google Play services are unavailable. */
    }
  }

  SubmissionQueue? queue;
  Timer? syncTimer;
  void startSync() {
    final session = api.session;
    if (profile == null ||
        session == null ||
        profile!['force_password_change'] == true)
      return;
    openPendingLink();
    if (queue?.session != session ||
        queue?.user != profile!['id'] ||
        queue?.active != true) {
      queue?.active = false;
      queue = SubmissionQueue(api, profile!['id'], session);
    }
    api.deferCommand = queue!.enqueueCommand;
    api.pendingSettings = queue!.pendingSettings;
    syncTimer?.cancel();
    void synchronize() {
      if (!locked && profile?['force_password_change'] != true) {
        unawaited(queue!.flush());
        unawaited(devicePush.sync(profile!['id']));
        unawaited(api.flushReadReceipts());
      }
    }

    syncTimer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => synchronize(),
    );
    synchronize();
  }

  final id = TextEditingController(),
      password = TextEditingController(),
      code = TextEditingController();
  bool locked = true,
      authenticating = false,
      retryUnlock = false,
      busy = false,
      dark = false,
      visible = false;
  String locale = 'ar', mode = 'login', challenge = '';
  Map<String, dynamic>? profile;
  String t(String ar, String en) => locale == 'ar' ? ar : en;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await devicePush.firstLaunch();
      unawaited(listenForLinks());
      if (mounted) await unlock();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        !api.pickingFile &&
        !authenticating &&
        !locked)
      updateHome(() => locked = true);
    if (state == AppLifecycleState.resumed && locked && !authenticating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && locked && !authenticating) unawaited(unlock());
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    syncTimer?.cancel();
    queue?.active = false;
    openedMessage?.cancel();
    foregroundMessage?.cancel();
    id.dispose();
    password.dispose();
    code.dispose();
    devicePush.detach();
    pushState.dispose();
    glassRoutes.revision.dispose();
    homeRevision.dispose();
    api.client.close();
    super.dispose();
  }

  Future<Map<String, dynamic>> loadProfile() async {
    final me = await api.page('/api/v1/pages/me', force: true);
    if (me['force_password_change'] == true) return me;
    if ((me['navigation'] as List).any((item) => item['key'] == 'dashboard')) {
      // On a first visit keep the sign-in/unlock screen until the dashboard is ready.
      try {
        await api.prepare(sectionPath('dashboard', api.project.value.id));
      } on ApiFailure catch (e) {
        if (e.status == 401) rethrow;
      } on Exception {
        /* The home screen provides a retry when offline. */
      }
    }
    for (final path in [
      '/api/v1/pages/security',
      '/api/v1/pages/notification-preferences',
      if (me['is_owner'] == true ||
          (me['permissions'] as List).contains('settings.edit'))
        '/api/v1/pages/system',
      '/api/options?resource=projects',
      '/api/options?resource=projects&selectable=1',
      '/api/options?resource=roles&selectable=1',
    ]) {
      unawaited(api.prepare(path).catchError((_) {}));
    }
    return me;
  }

  Future<void> unlock() async {
    if (authenticating) return;
    authenticating = true;
    if (mounted) setState(() {});
    try {
      locale = await api.storage.read(key: 'locale') ?? 'ar';
      api.locale = locale;
      dark = await api.storage.read(key: 'theme') == 'dark';
      unawaited(syncAppearance());
      if (mounted) setState(() {});
      final ok = await const MethodChannel(
        'online.beyondtrack.app/device',
      ).invokeMethod<bool>('unlock');
      if (ok != true) {
        toastError(
          t(
            'فعّل قفل الجهاز ثم أعد المحاولة',
            'Enable a device lock and retry',
          ),
        );
        return;
      }
      final storedSession = await api.storage.read(key: 'session');
      if (api.session != storedSession) {
        api.session = storedSession;
        profile = null;
      }
      if (api.session != null && profile == null) {
        try {
          profile = await loadProfile();
        } catch (e) {
          profile = null;
          toastError(e.toString());
        }
      }
      updateHome(() => locked = false);
      unawaited(restorePush());
      startSync();
    } catch (e) {
      toastError(e.toString());
    } finally {
      if (mounted)
        setState(() {
          authenticating = false;
          retryUnlock = locked;
        });
    }
  }

  Future<void> syncAppearance() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: dark
              ? Brightness.light
              : Brightness.dark,
        ),
      );
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await const MethodChannel(
        'online.beyondtrack.app/device',
      ).invokeMethod('appearance', {'dark': dark});
    } on PlatformException {
      /* Flutter can still render its local theme. */
    } on MissingPluginException {
      /* Widget tests and older runners. */
    }
  }

  Future<void> savingDisplay = Future.value();
  Future<void> preferences({String? language, bool? night}) async {
    updateHome(() {
      locale = language ?? locale;
      dark = night ?? dark;
      api.locale = locale;
    });
    if (night != null) unawaited(syncAppearance());
    final selectedLocale = locale, selectedTheme = dark ? 'dark' : 'light';
    final session = api.session;
    savingDisplay = savingDisplay
        .then((_) async {
          await WidgetsBinding.instance.endOfFrame;
          await api.storage.write(key: 'locale', value: selectedLocale);
          await api.storage.write(key: 'theme', value: selectedTheme);
          if (session != null && session == api.session) {
            if (queue != null && queue!.active && queue!.session == session) {
              await queue!.enqueueCommand({
                'command': 'local-display',
                'data': {'locale': selectedLocale, 'theme': selectedTheme},
              });
              unawaited(queue!.flush());
            } else {
              await api.call('/api/auth/display', {
                'locale': selectedLocale,
                'theme': selectedTheme,
              });
            }
          }
        })
        .catchError((Object e) {
          if (mounted && session == api.session) {
            toastError(e.toString());
          }
        });
    await savingDisplay;
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() => busy = true);
    homeRevision.value++;
    try {
      final data = switch (mode) {
        'otp' => {'challenge': challenge, 'code': code.text.trim()},
        'forgot' => {'email': id.text.trim()},
        'reset' => {
          'challenge': challenge,
          'code': code.text.trim(),
          'password': password.text,
        },
        _ => {
          'identifier': id.text.trim(),
          'password': password.text,
          'remember': true,
        },
      };
      final result = await api.call('/api/auth/$mode', data);
      if (mode == 'forgot' ||
          (mode == 'login' && result['challenge'] != null)) {
        challenge = result['challenge'] as String;
        mode = mode == 'forgot' ? 'reset' : 'otp';
        password.clear();
        code.clear();
      } else if (mode == 'reset') {
        mode = 'login';
        if (profile != null) startSync();
        password.clear();
        code.clear();
      } else {
        profile = await loadProfile();
        unawaited(restorePush());
        password.clear();
        code.clear();
        mode = 'login';
        if (profile != null) startSync();
      }
    } catch (e) {
      toastError(e.toString());
    } finally {
      if (mounted) {
        setState(() => busy = false);
        homeRevision.value++;
      }
    }
  }

  Future<void> logout(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('تسجيل الخروج؟', 'Sign out?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('خروج', 'Sign out')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await endSession();
  }

  Future<void> endSession() async {
    try {
      bool offline = false;
      try {
        await api.call('/api/auth/logout', {});
      } catch (_) {
        offline = true;
      }
      devicePush.detach();
      pushEnabled = false;
      notifiedRequest = null;
      syncTimer?.cancel();
      queue?.active = false;
      queue = null;
      await api.clear();
      updateHome(() => profile = null);
      if (offline && mounted)
        TrackToast.info(
          context,
          t(
            'خرجت من الجهاز فقط. تعذر تأكيد إنهاء الجلسة على الخادم',
            'Signed out locally. Server sign-out could not be confirmed.',
          ),
        );
    } catch (e) {
      toastError(e.toString());
    }
  }

  Widget logo() => SvgPicture.asset(
    'assets/brand/${dark ? 'logo-dark' : 'logo'}.svg',
    width: 112,
  );
  @override
  Widget build(BuildContext context) {
    final scheme = trackColors(dark);
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: scheme.outlineVariant),
    );
    return MaterialApp(
      scrollBehavior: const _TrackScrollBehavior(),
      navigatorObservers: [glassRoutes],
      scaffoldMessengerKey: messenger,
      debugShowCheckedModeBanner: false,
      locale: Locale(locale),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeAnimationDuration:
          MediaQuery.maybeDisableAnimationsOf(context) == true
          ? Duration.zero
          : const Duration(milliseconds: 180),
      builder: (context, child) => Directionality(
        textDirection: locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AbsorbPointer(
              absorbing: locked,
              child: ExcludeSemantics(
                excluding: locked,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom > 0
                        ? 44
                        : 0,
                  ),
                  child: GlassScope(
                    routes: glassRoutes,
                    locked: locked,
                    child: child!,
                  ),
                ),
              ),
            ),
            if (!locked && MediaQuery.viewInsetsOf(context).bottom > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.viewInsetsOf(context).bottom,
                height: 44,
                child: Material(
                  color: scheme.surface,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      child: Text(locale == 'ar' ? 'تم' : 'Done'),
                    ),
                  ),
                ),
              ),
            if (locked)
              Positioned.fill(
                child: _OpeningScreen(
                  onRetry: unlock,
                  arabic: locale == 'ar',
                  dark: dark,
                  retry: retryUnlock && !authenticating,
                ),
              ),
          ],
        ),
      ),
      theme: ThemeData(
        colorScheme: scheme.copyWith(shadow: Colors.transparent),
        shadowColor: Colors.transparent,
        actionIconTheme: ActionIconThemeData(
          backButtonIconBuilder: (_) =>
              const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {
            ...const PageTransitionsTheme().builders,
            TargetPlatform.android: const InteractivePageMotion(),
            TargetPlatform.iOS: const InteractivePageMotion(),
          },
        ),
        dialogTheme: DialogThemeData(
          elevation: 0,
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: scheme.surfaceContainerLow, width: .6),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surfaceContainerLow,
            side: BorderSide.none,
          ),
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? (dark ? Colors.white : Colors.black)
                : null,
          ),
          checkColor: WidgetStatePropertyAll(
            dark ? Colors.black : Colors.white,
          ),
        ),
        radioTheme: RadioThemeData(
          fillColor: WidgetStatePropertyAll(dark ? Colors.white : Colors.black),
        ),
        switchTheme: SwitchThemeData(
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? trackGreen : null,
          ),
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : null,
          ),
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected)
                  ? (dark ? Colors.black : Colors.white)
                  : scheme.onSurface,
            ),
            side: const WidgetStatePropertyAll(BorderSide.none),
            backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected)
                  ? (dark ? Colors.white : Colors.black)
                  : scheme.surfaceContainerLow,
            ),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
          disabledElevation: 0,
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: scheme.surface,
          surfaceTintColor: Colors.transparent,
        ),
        dividerTheme: DividerThemeData(
          color: scheme.outlineVariant,
          thickness: .5,
        ),
        expansionTileTheme: const ExpansionTileThemeData(
          shape: Border(),
          collapsedShape: Border(),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          toolbarHeight: 72,
          elevation: 0,
          scrolledUnderElevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
        ),
        fontFamily: locale == 'ar' ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans',
        scaffoldBackgroundColor: dark ? Colors.black : Colors.white,
        chipTheme: ChipThemeData(
          side: BorderSide.none,
          backgroundColor: scheme.surfaceContainerLow,
          labelStyle: TextStyle(color: scheme.onSurface),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: false,
          border: fieldBorder,
          enabledBorder: fieldBorder,
          disabledBorder: fieldBorder,
          focusedBorder: fieldBorder.copyWith(
            borderSide: BorderSide(color: scheme.primary, width: 1.5),
          ),
          errorBorder: fieldBorder.copyWith(
            borderSide: BorderSide(color: scheme.error),
          ),
          focusedErrorBorder: fieldBorder.copyWith(
            borderSide: BorderSide(color: scheme.error, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            elevation: 0,
            backgroundColor: blue,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
        ),
      ),
      home: ValueListenableBuilder<int>(
        valueListenable: homeRevision,
        builder: (context, _, __) => Builder(
          key: homePage,
          builder: (ctx) => profile == null
              ? login(ctx)
              : profile!['force_password_change'] == true
              ? FirstPasswordPage(
                  key: ValueKey(profile!['id']),
                  arabic: locale == 'ar',
                  save: savePassword,
                  refresh: refreshAfterPassword,
                  logout: () => logout(ctx),
                )
              : Overview(
                  key: ValueKey(profile!['id']),
                  api: api,
                  queue: queue,
                  profile: profile!,
                  arabic: locale == 'ar',
                  account: account(ctx),
                ),
        ),
      ),
    );
  }

  Widget languageControl() => SegmentedButton<String>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: 'ar', label: Text('AR')),
      ButtonSegment(value: 'en', label: Text('EN')),
    ],
    selected: {locale},
    onSelectionChanged: (v) => preferences(language: v.single),
  );
  Widget appearanceControl() => SegmentedButton<bool>(
    showSelectedIcon: false,
    segments: [
      ButtonSegment(
        value: false,
        icon: const Icon(Icons.light_mode_outlined),
        tooltip: t('فاتح', 'Light'),
      ),
      ButtonSegment(
        value: true,
        icon: const Icon(Icons.dark_mode_outlined),
        tooltip: t('داكن', 'Dark'),
      ),
    ],
    selected: {dark},
    onSelectionChanged: (v) => preferences(night: v.single),
  );

  Widget login(BuildContext context) {
    final title = switch (mode) {
      'otp' => t('رمز التحقق', 'Verification code'),
      'forgot' => t('استعادة الحساب', 'Recover account'),
      'reset' => t('تعيين كلمة مرور جديدة', 'Reset password'),
      _ => t('تسجيل الدخول', 'Sign in'),
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              languageControl(),
              const SizedBox(width: 8),
              appearanceControl(),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: logo()),
                    const SizedBox(height: 32),
                    Text(title, style: const TextStyle(fontSize: 22)),
                    const SizedBox(height: 16),
                    if (mode == 'login' || mode == 'forgot')
                      TextField(
                        controller: id,
                        autofillHints: [
                          mode == 'forgot'
                              ? AutofillHints.email
                              : AutofillHints.username,
                        ],
                        decoration: InputDecoration(
                          labelText: mode == 'forgot'
                              ? t('البريد الإلكتروني', 'Email')
                              : t(
                                  'اسم المستخدم أو الهاتف',
                                  'Username or phone',
                                ),
                        ),
                      ),
                    if (mode == 'otp' || mode == 'reset')
                      TextField(
                        controller: code,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [OtpDigitInputFormatter()],
                        decoration: InputDecoration(
                          labelText: t('رمز التحقق', 'Verification code'),
                        ),
                      ),
                    if (mode == 'login' || mode == 'reset') ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: password,
                        obscureText: !visible,
                        autofillHints: [
                          mode == 'reset'
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: t('كلمة المرور', 'Password'),
                          suffixIcon: IconButton(
                            icon: Icon(
                              visible ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () => setState(() => visible = !visible),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(busy ? '…' : title),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              mode = mode == 'login' ? 'forgot' : 'login';
                              password.clear();
                              code.clear();
                            }),
                      child: Text(
                        mode == 'login'
                            ? t('نسيت كلمة المرور؟', 'Forgot password?')
                            : t('العودة للدخول', 'Back to sign in'),
                      ),
                    ),
                    legalLinks(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget legalLinks() => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final item in [
        ('privacy', t('سياسة الخصوصية', 'Privacy policy')),
        ('terms', t('الشروط والأحكام', 'Terms and conditions')),
      ])
        TextButton(
          child: Text(item.$2),
          onPressed: () async {
            try {
              await const MethodChannel(
                'online.beyondtrack.app/device',
              ).invokeMethod<void>('openLegalPage', item.$1);
            } on PlatformException {
              TrackToast.info(
                context,
                'https://www.beyond-track.online/${item.$1}',
                selectable: true,
              );
            }
          },
        ),
    ],
  );

  Future<void> savePassword(String current, String next) async {
    await api.call('/api/commands', {
      'command': 'password',
      'data': {'current': current, 'password': next},
    });
  }

  Future<void> refreshAfterPassword() async {
    final session = api.session;
    final me = await loadProfile();
    if (!mounted || session != api.session) return;
    if (me['force_password_change'] == true) {
      throw StateError(t('تعذر تحديث الحساب', 'Could not refresh account'));
    }
    updateHome(() => profile = me);
    startSync();
    unawaited(restorePush());
  }

  Future<void> changePassword(BuildContext context) async {
    String current = '', next = '';
    final confirmed = await showTrackSheet<bool>(
      context,
      SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t('تغيير كلمة المرور', 'Change password'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 20),
            TextField(
              obscureText: true,
              onChanged: (v) => current = v,
              decoration: InputDecoration(
                labelText: t('كلمة المرور الحالية', 'Current password'),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              obscureText: true,
              onChanged: (v) => next = v,
              decoration: InputDecoration(
                labelText: t('كلمة المرور الجديدة', 'New password'),
                helperText: passwordHint(locale == 'ar'),
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 20),
            Builder(
              builder: (ctx) => SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(t('حفظ', 'Save')),
                ),
              ),
            ),
          ],
        ),
      ),
      height: .43,
    );
    if (confirmed != true) return;
    try {
      await savePassword(current, next);
      await refreshAfterPassword();
    } catch (e) {
      toastError(e.toString());
    }
  }

  Widget preferenceToggle(
    String title,
    bool value,
    IconData first,
    IconData second,
    String firstLabel,
    String secondLabel,
    ValueChanged<bool> change,
  ) => MergeSemantics(
    child: ListTile(
      title: Text(title),
      subtitle: Text(value ? firstLabel : secondLabel),
      leading: Icon(value ? first : second, size: 20),
      trailing: GlassSwitch(value: value, onChanged: change),
      onTap: () => change(!value),
    ),
  );

  Widget account(BuildContext context) {
    final me = profile!;
    Widget tile(IconData icon, String title, {VoidCallback? tap}) => ListTile(
      leading: Icon(
        icon,
        color: dark ? const Color(0xffb0b0b0) : const Color(0xff858585),
        size: 24,
      ),
      title: Text(title, style: const TextStyle(fontSize: 16)),
      trailing: Icon(Icons.chevron_right, size: 18),
      onTap: tap,
    );
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom + 86,
        ),
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 20,
              16,
              22,
            ),
            decoration: BoxDecoration(
              color: blue,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Color(0x33ffffff),
                  child: Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  me['name'],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: headerBadge,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 3,
                      horizontal: 12,
                    ),
                    child: Text(
                      (me['job_title'] as String?)?.trim().isNotEmpty == true
                          ? me['job_title']
                          : me['role_name'],
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          tile(
            Icons.manage_accounts_outlined,
            t('إعدادات الحساب', 'Account settings'),
            tap: () async {
              final updated = await Navigator.of(context).push<Map>(
                trackPageRoute(
                  context,
                  builder: (_) => ProfileSettings(api: api, profile: me),
                ),
              );
              if (updated != null && mounted && profile?['id'] == me['id'])
                updateHome(
                  () =>
                      profile = {...me, ...Map<String, dynamic>.from(updated)},
                );
            },
          ),
          tile(
            Icons.tune_outlined,
            t('التفضيلات', 'Preferences'),
            tap: () => showTrackSheet<void>(
              context,
              StatefulBuilder(
                builder: (ctx, update) {
                  final ar = Localizations.localeOf(ctx).languageCode == 'ar';
                  final night = Theme.of(ctx).brightness == Brightness.dark;
                  return ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    children: [
                      preferenceToggle(
                        ar ? 'اللغة' : 'Language',
                        ar,
                        Icons.translate,
                        Icons.language,
                        'العربية',
                        'English',
                        (v) => preferences(language: v ? 'ar' : 'en'),
                      ),
                      preferenceToggle(
                        ar ? 'المظهر' : 'Appearance',
                        night,
                        Icons.dark_mode_outlined,
                        Icons.light_mode_outlined,
                        ar ? 'داكن' : 'Dark',
                        ar ? 'فاتح' : 'Light',
                        (v) => preferences(night: v),
                      ),
                    ],
                  );
                },
              ),
              height: .82,
            ),
          ),
          if (me['force_password_change'] != true)
            for (final item in [
              (
                'security',
                Icons.security,
                t('الأمان والجلسات', 'Security and sessions'),
              ),
              (
                'notification-preferences',
                Icons.tune,
                t('تفضيلات الإشعارات', 'Notification preferences'),
              ),
            ])
              tile(
                item.$2,
                item.$3,
                tap: () async {
                  if (!context.mounted) return;
                  await Navigator.of(context).push(
                    trackPageRoute(
                      context,
                      builder: (settingsContext) => AccountSettings(
                        closeCurrent: () async {
                          await endSession();
                          if (settingsContext.mounted && profile == null)
                            Navigator.of(
                              settingsContext,
                            ).popUntil((r) => r.isFirst);
                        },
                        api: api,
                        deviceSwitch: item.$1 != 'notification-preferences'
                            ? null
                            : ValueListenableBuilder(
                                valueListenable: pushState,
                                builder: (ctx, state, _) => GlassSwitchListTile(
                                  title: ValueListenableBuilder<bool>(
                                    valueListenable: devicePush.pending,
                                    builder: (context, pending, _) => Text(
                                      t(
                                            'إشعارات الجهاز',
                                            'Push notifications',
                                          ) +
                                          (pending
                                              ? t(
                                                  ' • بانتظار المزامنة',
                                                  ' • Pending sync',
                                                )
                                              : ''),
                                    ),
                                  ),
                                  value: state.enabled,
                                  onChanged: state.busy ? null : togglePush,
                                ),
                              ),
                        section: item.$1,
                        title: item.$3,
                        owner: me['is_owner'] == true,
                        manageSystem:
                            me['is_owner'] == true ||
                            (me['permissions'] as List).contains(
                              'settings.edit',
                            ),
                      ),
                    ),
                  );
                },
              ),
          tile(
            Icons.password,
            t('تغيير كلمة المرور', 'Change password'),
            tap: () => changePassword(context),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: const StadiumBorder(),
                  backgroundColor: dark
                      ? const Color(0xff421f23)
                      : const Color(0xffffe9e9),
                  foregroundColor: dark
                      ? const Color(0xffffa4a4)
                      : const Color(0xffb32632),
                ),
                onPressed: () => logout(context),
                child: Text(
                  t('تسجيل الخروج', 'Sign out'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          legalLinks(),
        ],
      ),
    );
  }
}
