import 'package:flutter/material.dart';
import 'dart:async';
import 'api.dart';
import 'session_card.dart';
import 'section_labels.dart';
import 'track_header.dart';
import 'track_widgets.dart';

class AccountSettings extends StatefulWidget {
  const AccountSettings({
    super.key,
    required this.api,
    required this.section,
    required this.title,
    required this.owner,
    this.deviceSwitch,
    this.closeCurrent,
    this.manageSystem = false,
  });
  final TrackApi api;
  final String section, title;
  final bool owner, manageSystem;
  final Widget? deviceSwitch;
  final Future<void> Function()? closeCurrent;
  @override
  State<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettings> {
  bool get includeSystem => widget.manageSystem && !security;
  Map systemSettings = {};
  final systemPolicies = <Map<String, dynamic>>[];
  bool get security => widget.section == 'security';
  String t(String ar, String en) => widget.api.locale == 'ar' ? ar : en;
  bool busy = true, ready = false, otp = false;
  bool preferencesReady = false, systemDirty = false;
  AppLifecycleListener? lifecycle;
  Timer? refreshTimer;
  @override
  void dispose() {
    refreshTimer?.cancel();
    lifecycle?.dispose();
    super.dispose();
  }

  String error = '', current = '';
  String? next;
  final sessions = <Map>[], policies = <Map<String, dynamic>>[];
  final forced = <int>{};
  @override
  void initState() {
    super.initState();
    if (security) {
      final cached = widget.api.snapshot('/api/v1/pages/security');
      if (cached != null) hydrate(null, cached, null, null);
      refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!busy &&
            next == null &&
            sessions.length <= 25 &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            ModalRoute.of(context)?.isCurrent == true)
          load();
      });
      lifecycle = AppLifecycleListener(
        onResume: () {
          if (!busy) load();
        },
      );
    } else {
      final preferences = widget.api.snapshot(_preferencesPath);
      final system = includeSystem ? widget.api.snapshot(_systemPath) : null;
      if (preferences != null && (!includeSystem || system != null)) {
        hydrate(preferences, null, null, system);
      }
    }
    load();
  }

  static const _preferencesPath = '/api/v1/pages/notification-preferences';
  static const _systemPath = '/api/v1/pages/system';

  Future<Map?> _pending(String command) async {
    try {
      return await widget.api.pendingSettings?.call(command);
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      Map? pendingSystem;
      if (security) {
        final sec = await widget.api.page(
          '/api/v1/pages/security',
          force: true,
          preview: (cached) {
            if (mounted && !ready)
              setState(() => hydrate(null, cached, null, null));
          },
        );
        if (!mounted) return;
        preferencesReady = true;
        hydrate(null, sec, null, null);
      } else {
        Future<Map?> readSystem() async {
          if (!includeSystem) return null;
          try {
            return await widget.api.page(_systemPath);
          } catch (e) {
            error = e.toString();
            return null;
          }
        }

        final results = await Future.wait<Map?>([
          widget.api.page(_preferencesPath),
          readSystem(),
          _pending('preferences'),
          if (includeSystem) _pending('settings'),
        ]);
        if (!mounted) return;
        if (includeSystem) pendingSystem = results[3];
        if (includeSystem && results[1] == null) {
          systemSettings = {};
          systemPolicies.clear();
        }
        hydrate(results[0], null, results[2], results[1]);
      }
      if (pendingSystem != null && includeSystem) {
        systemSettings = Map.of(pendingSystem);
        final saved = systemSettings.remove('policies') as List;
        systemPolicies
          ..clear()
          ..addAll(saved.cast<Map<String, dynamic>>());
      }
    } catch (e) {
      error = e.toString();
      if (mounted && !(e is ApiFailure && e.status == 0))
        TrackToast.error(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void hydrate(Map? res, Map? sec, Map? pending, Map? sys) {
    if (res != null) {
      policies.clear();
      forced.clear();
      final prefs = {for (final p in res['preferences'] ?? []) p['type']: p};
      for (final p in res['policies']) {
        if (p['forced'] == true) forced.add(p['type']);
        final pref = p['forced'] == true ? p : prefs[p['type']] ?? p;
        policies.add({
          'type': p['type'],
          'inApp': pref['in_app'],
          'email': pref['email'],
          'whatsapp': pref['whatsapp'],
        });
      }
      preferencesReady = true;
    }
    if (sec != null) {
      otp = sec['otpEnabled'];
      preferencesReady = true;
      current = sec['current'];
      final incoming = (sec['sessions']['items'] as List).cast<Map>();
      next = sec['sessions']['next'];
      final ids = incoming.map((s) => s['id']).toSet();
      final inactive = [
        if (next == null)
          for (final s in sessions)
            if (!ids.contains(s['id'])) {...s, 'closed': true},
      ];
      sessions
        ..clear()
        ..addAll(incoming)
        ..addAll(inactive);
    }
    if (pending != null) {
      final overrides = {
        for (final entry in pending['preferences'] ?? []) entry['type']: entry,
      };
      for (final policy in policies) {
        final override = overrides[policy['type']];
        if (override != null && !forced.contains(policy['type']))
          policy.addAll(Map<String, dynamic>.from(override));
      }
    }
    ready = (security && sec != null) || (!security && res != null);
    if (sys != null && includeSystem) {
      final v = sys['settings'];
      systemSettings = {
        'otpRequired': v['otp_required'],
        'defaultTheme': v['default_theme'],
        'digits': v['digits'],
        'readNotificationDays': v['read_notification_days'],
        'whatsappEnabled': v['whatsapp_enabled'],
      };
      systemPolicies
        ..clear()
        ..addAll([
          for (final p in sys['policies'])
            {
              'type': p['type'],
              'inApp': p['in_app'],
              'email': p['email'],
              'whatsapp': p['whatsapp'],
              'forced': p['forced'],
            },
        ]);
      systemDirty = false;
    }
  }

  Future<void> run(
    Future<void> Function() task, {
    String? successMessage,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await task();
      if (mounted && successMessage != null)
        TrackToast.success(context, successMessage);
    } catch (e) {
      error = e.toString();
      if (mounted) TrackToast.error(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!preferencesReady) {
      TrackToast.error(
        context,
        t(
          'تعذر تحميل التفضيلات. أعد المحاولة قبل الحفظ.',
          'Preferences could not be loaded. Retry before saving.',
        ),
      );
      return;
    }
    if (includeSystem && systemDirty) {
      final days = systemSettings['readNotificationDays'];
      if (days is! int || days < 1 || days > 365) {
        TrackToast.error(
          context,
          t('أدخل مدة بين يوم و365 يومًا', 'Enter a value from 1 to 365 days'),
        );
        return;
      }
    }
    var systemSent = true;
    final savingSystem =
        includeSystem && systemDirty && systemSettings.isNotEmpty;
    if (savingSystem)
      systemSent = await widget.api.sendOrQueue({
        'command': 'settings',
        'data': {...systemSettings, 'policies': systemPolicies},
      });
    if (savingSystem) systemDirty = false;
    final sent = await widget.api
        .sendOrQueue({
          'command': 'preferences',
          'data': {'preferences': policies},
        })
        .catchError((Object e) {
          if (savingSystem)
            throw ApiFailure(
              0,
              (systemSent
                      ? t('تم حفظ النظام فقط', 'Only system settings saved')
                      : t(
                          'إعدادات النظام بانتظار المزامنة',
                          'System settings queued',
                        )) +
                  ' — ' +
                  e.toString(),
            );
          throw e;
        });
    if (mounted) {
      TrackToast.success(
        context,
        sent && systemSent
            ? t('تم الحفظ بنجاح', 'Saved successfully')
            : t(
                'حُفظ على الجهاز بانتظار المزامنة',
                'Saved on this device, pending sync',
              ),
      );
      Navigator.pop(context);
    }
  }

  Widget toggle(String label, bool value, ValueChanged<bool>? change) =>
      GlassSwitchListTile(
        title: Text(label),
        value: value,
        onChanged: busy ? null : change,
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TrackHeader(
      api: widget.api,
      title: widget.title,
      selectable: false,
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!ready && busy)
          const SkeletonCards(layout: SkeletonLayout.settings, count: 4),
        if (ready && widget.deviceSwitch != null) widget.deviceSwitch!,
        if (error.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IconButton(
              tooltip: t('إعادة المحاولة', 'Retry'),
              icon: const Icon(Icons.refresh),
              onPressed: load,
            ),
          ),
        if (ready) ...[
          if (security) ...[
            toggle(
              t('التحقق بخطوتين', 'Two-step verification'),
              otp,
              preferencesReady
                  ? (v) => run(() async {
                      final previous = otp;
                      setState(() => otp = v);
                      try {
                        await widget.api.call('/api/commands', {
                          'command': 'preferences',
                          'data': {'otpEnabled': v},
                        });
                      } catch (_) {
                        if (mounted) setState(() => otp = previous);
                        rethrow;
                      }
                    })
                  : null,
            ),
            for (final s in sessions)
              SessionCard(
                key: ValueKey(s['id']),
                session: s,
                current: s['id'] == current,
                arabic: widget.api.locale == 'ar',
                busy: busy,
                onClose: s['id'] == current
                    ? widget.closeCurrent
                    : () => run(
                        () async {
                          await widget.api.call('/api/commands', {
                            'command': 'revoke-session',
                            'data': {'id': s['id']},
                          });
                          sessions[sessions.indexOf(s)] = {
                            ...s,
                            'closed': true,
                          };
                        },
                        successMessage: t('تم إغلاق الجلسة', 'Session closed'),
                      ),
              ),
            if (next != null)
              TextButton(
                child: Text(t('المزيد', 'More')),
                onPressed: busy
                    ? null
                    : () => run(() async {
                        final r = await widget.api.page(
                          Uri(
                            path: '/api/v1/pages/security',
                            queryParameters: {'cursor': next!},
                          ).toString(),
                        );
                        sessions.addAll(
                          (r['sessions']['items'] as List).cast<Map>(),
                        );
                        next = r['sessions']['next'];
                      }),
              ),
          ] else
            for (final p in policies)
              ExpansionTile(
                title: Text(
                  (widget.api.locale == 'ar'
                      ? notificationsArabic
                      : notificationsEnglish)[p['type']],
                ),
                children: [
                  for (final entry in {
                    'inApp': t('داخل التطبيق', 'In app'),
                    'email': t('البريد الإلكتروني', 'Email'),
                    'whatsapp': t('واتساب', 'WhatsApp'),
                  }.entries)
                    toggle(
                      entry.value,
                      p[entry.key],
                      forced.contains(p['type'])
                          ? null
                          : (v) => setState(() => p[entry.key] = v),
                    ),
                ],
              ),
          if (includeSystem && systemSettings.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              t('إعدادات النظام', 'System settings'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            toggle(
              t('تفعيل واتساب', 'Enable WhatsApp'),
              systemSettings['whatsappEnabled'] == true,
              (v) => setState(() {
                systemSettings['whatsappEnabled'] = v;
                systemDirty = true;
              }),
            ),
            toggle(
              t('فرض رمز التحقق', 'Require verification code'),
              systemSettings['otpRequired'] == true,
              widget.owner
                  ? (v) => setState(() {
                      systemSettings['otpRequired'] = v;
                      systemDirty = true;
                    })
                  : null,
            ),
            TextFormField(
              initialValue: systemSettings['readNotificationDays'].toString(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t(
                  'مدة الاحتفاظ بالإشعارات بالأيام',
                  'Notification retention in days',
                ),
              ),
              onChanged: (v) => setState(() {
                systemSettings['readNotificationDays'] = int.tryParse(v);
                systemDirty = true;
              }),
            ),
            for (final p in systemPolicies)
              ExpansionTile(
                title: Text(
                  (widget.api.locale == 'ar'
                      ? notificationsArabic
                      : notificationsEnglish)[p['type']],
                ),
                children: [
                  for (final e in {
                    'inApp': t('داخل التطبيق', 'In app'),
                    'email': t('البريد', 'Email'),
                    'whatsapp': t('واتساب', 'WhatsApp'),
                    'forced': t('إلزامي', 'Required'),
                  }.entries)
                    toggle(
                      e.value,
                      p[e.key] == true,
                      (v) => setState(() {
                        p[e.key] = v;
                        systemDirty = true;
                      }),
                    ),
                ],
              ),
          ],
          if (!security)
            FilledButton(
              onPressed: busy || !preferencesReady ? null : () => run(save),
              child: Text(t('حفظ', 'Save')),
            ),
        ],
      ],
    ),
  );
}

class ProfileSettings extends StatefulWidget {
  const ProfileSettings({super.key, required this.api, required this.profile});
  final TrackApi api;
  final Map profile;
  @override
  State<ProfileSettings> createState() => _ProfileSettingsState();
}

class _ProfileSettingsState extends State<ProfileSettings> {
  late String name = widget.profile['name'],
      username = widget.profile['username'];
  bool editing = false, saving = false;
  String t(String ar, String en) => widget.api.locale == 'ar' ? ar : en;
  final form = GlobalKey<FormState>();
  Future<void> save() async {
    if (!form.currentState!.validate() || saving) return;
    setState(() => saving = true);
    try {
      final saved = await widget.api.call('/api/commands', {
        'command': 'self-profile',
        'data': {'name': name, 'username': username},
      });
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TrackHeader(
      api: widget.api,
      selectable: false,
      title: t('إعدادات الحساب', 'Account settings'),
      trailing: widget.profile['force_password_change'] == true
          ? null
          : TextButton(
              style: TextButton.styleFrom(
                backgroundColor: headerBadge,
                foregroundColor: Colors.white,
              ),
              onPressed: saving
                  ? null
                  : editing
                  ? save
                  : () => setState(() => editing = true),
              child: Text(editing ? t('حفظ', 'Save') : t('تعديل', 'Edit')),
            ),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final field in [
            ('name', t('الاسم', 'Name')),
            ('username', t('اسم المستخدم', 'Username')),
            ('job_title', t('المسمى الوظيفي', 'Job title')),
            ('email', t('البريد الإلكتروني', 'Email')),
            ('phone', t('رقم الهاتف', 'Phone')),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                initialValue: widget.profile[field.$1]?.toString() ?? '—',
                readOnly:
                    !editing ||
                    saving ||
                    !['name', 'username'].contains(field.$1),
                decoration: InputDecoration(
                  labelText: field.$2,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                validator: (v) {
                  if (field.$1 == 'username' &&
                      !RegExp(
                        r'^[A-Za-z0-9._-]{3,80}$',
                      ).hasMatch(v?.trim() ?? ''))
                    return t(
                      'استخدم 3 إلى 80 حرفًا لاتينيًا أو رقمًا أو . _ -',
                      'Use 3–80 letters, digits, or . _ -',
                    );
                  if (field.$1 == 'name' &&
                      ((v ?? '').trim().isEmpty || v!.trim().length > 150))
                    return t(
                      'أدخل اسمًا من 1 إلى 150 حرفًا',
                      'Enter a name of 1–150 characters',
                    );
                  return null;
                },
                onChanged: (v) {
                  if (field.$1 == 'name') name = v;
                  if (field.$1 == 'username') username = v;
                },
              ),
            ),
        ],
      ),
    ),
  );
}
