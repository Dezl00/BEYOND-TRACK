import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'dart:math' show max;
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'request_form.dart';
import 'requests_list.dart';
import 'sections.dart';
import 'submissions.dart';
import 'track_header.dart';
import 'page_motion.dart';

class Overview extends StatefulWidget {
  const Overview({
    super.key,
    required this.api,
    required this.profile,
    required this.arabic,
    required this.queue,
    required this.account,
  });
  final TrackApi api;
  final Map<String, dynamic> profile;
  final bool arabic;
  final SubmissionQueue? queue;
  final Widget account;
  @override
  State<Overview> createState() => _OverviewState();
}

class _OverviewState extends State<Overview>
    with SingleTickerProviderStateMixin {
  late final back = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  bool returning = false;
  Future<void> finishTab(bool commit) async {
    final source = active;
    final target = commit ? back.value.sign : 0.0;
    returning = true;
    try {
      await back
          .animateTo(
            target,
            duration: settleDuration((target - back.value).abs()),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
      if (mounted && commit && source == active && GlassScope.visible(context))
        previousTab();
    } on TickerCanceled {
      return;
    } finally {
      if (mounted) {
        back.value = 0;
        returning = false;
      }
    }
  }

  final history = <String>['home'];
  String get active => history.last;
  String? get previous =>
      history.length > 1 ? history[history.length - 2] : null;

  void previousTab() {
    if (previous == null || ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => history.removeLast());
    if (active == 'home') refreshHome();
  }

  final visited = {'home'};
  int generation = 0;
  Map<String, dynamic>? dashboard;
  String issue = '';
  int unreadCount = 0;
  String get project => widget.api.project.value.id;
  Set<String> get navigation => (widget.profile['navigation'] as List)
      .map((n) => n['key'] as String)
      .toSet();
  bool get canCreate =>
      (widget.profile['permissions'] as List).contains('requests.create');
  String t(String ar, String en) => widget.arabic ? ar : en;
  List<String> get tabs => [
    'home',
    if (requestSources(navigation).isNotEmpty) 'requests',
    'sections',
    'account',
  ];
  Map<String, String> get labels => {
    'home': t('الرئيسية', 'Home'),
    'requests': t('الطلبات', 'Requests'),
    'sections': t('الأقسام', 'Sections'),
    'account': t('الحساب', 'Account'),
  };
  String navKey(String key) => tabs.contains(key) ? key : 'sections';
  bool get hasStats => navigation.contains('dashboard');
  String get dashboardPath => sectionPath('dashboard', project);

  @override
  void initState() {
    super.initState();
    dashboard = widget.api.snapshot(dashboardPath);
    widget.api.project.addListener(projectChanged);
    widget.api.changes.addListener(refreshHome);
    widget.queue?.addListener(queueChanged);
    refreshHome();
    widget.api.inboxRevision.addListener(refreshUnread);
    warmRequests();
  }

  int offlineWarmVersion = 0;
  Future<void> warmOfflinePages() async {
    final version = ++offlineWarmVersion,
        api = widget.api,
        session = api.session;
    if (widget.queue == null || session == null) return;
    final selected = project;
    final paths = <String>{
      '/api/options?resource=projects',
      for (final key in {
        ...allowedSections(widget.profile),
        ...requestSources(navigation),
        if (navigation.contains('dashboard')) 'dashboard',
      })
        sectionPath(key, selected),
      if (navigation.contains('notifications')) '/api/v1/pages/notifications',
      '/api/v1/pages/security',
      '/api/v1/pages/notification-preferences',
      if (selected.isNotEmpty)
        Uri(
          path: '/api/options',
          queryParameters: {
            'resource': 'materials',
            'selectable': '1',
            'project': selected,
          },
        ).toString(),
    };
    final details = <String>{};
    for (final path in paths) {
      if (!mounted || version != offlineWarmVersion || session != api.session)
        return;
      try {
        await api.prepare(path);
        if (path == sectionPath('requests', selected) ||
            path == dashboardPath) {
          final data = api.snapshot(path);
          for (final row in data?['items'] ?? data?['latest'] ?? []) {
            if (row['id'] is String) details.add('/api/requests/' + row['id']);
          }
        }
      } on ApiFailure catch (e) {
        if (e.status == 0 || e.status == 401) return;
      } catch (_) {
        return;
      }
    }
    for (final path in details) {
      if (!mounted || version != offlineWarmVersion || session != api.session)
        return;
      try {
        await api.prepare(path);
      } on ApiFailure catch (e) {
        if (e.status == 0 || e.status == 401) return;
      } catch (_) {
        return;
      }
    }
  }

  void warmRequests() {
    unawaited(warmOfflinePages());
    if (navigation.contains('requests')) {
      unawaited(
        widget.api
            .prepare(sectionPath('requests', project))
            .catchError((Object _) {}),
      );
    }
  }

  @override
  void didUpdateWidget(Overview old) {
    super.didUpdateWidget(old);
    if (old.queue != widget.queue) {
      old.queue?.removeListener(queueChanged);
      widget.queue?.addListener(queueChanged);
    }
    if (old.arabic != widget.arabic) projectChanged();
  }

  void queueChanged() {
    if (mounted) setState(() {});
  }

  void projectChanged() {
    setState(() {
      dashboard = widget.api.snapshot(dashboardPath);
    });
    refreshHome();
    warmRequests();
  }

  void refreshHome() {
    unawaited(loadHome());
    unawaited(refreshUnread());
  }

  int unreadGeneration = 0;
  Future<void> refreshUnread() async {
    final revision = ++unreadGeneration;
    if (!navigation.contains('notifications')) return;
    try {
      final result = await widget.api.call('/api/live');
      if (mounted && revision == unreadGeneration)
        setState(() => unreadCount = (result['unread'] as num?)?.toInt() ?? 0);
    } catch (_) {
      /* Keep the last known count while offline. */
    }
  }

  Future<void> loadHome({bool force = false}) async {
    if (!hasStats) return;
    final revision = ++generation;
    void apply(Map<String, dynamic> page) {
      if (mounted && revision == generation)
        setState(() {
          dashboard = page;
          issue = '';
        });
    }

    try {
      apply(await widget.api.page(dashboardPath, force: force, preview: apply));
    } catch (e) {
      if (mounted && revision == generation) {
        setState(() {
          if (e is ApiFailure && [401, 403, 404].contains(e.status))
            dashboard = null;
          issue = e.toString();
        });
        TrackToast.error(context, e.toString());
      }
    }
  }

  @override
  void dispose() {
    back.dispose();
    widget.api.project.removeListener(projectChanged);
    widget.api.changes.removeListener(refreshHome);
    widget.api.inboxRevision.removeListener(refreshUnread);
    widget.queue?.removeListener(queueChanged);
    super.dispose();
  }

  Future<void> select(String key) async {
    if (active == key) return;
    if (!tabs.contains(key) && !allowedSections(widget.profile).contains(key))
      return;
    setState(() {
      visited.removeWhere((item) => !tabs.contains(item));
      visited.add(key);
      if (key == 'home') {
        history.clear();
      } else {
        history.remove(key);
      }
      history.add(key);
    });
    if (key == 'home') refreshHome();
  }

  Future<void> open(String key) async {
    if (key == 'settings') key = 'account';
    if (tabs.contains(key)) {
      await select(key);
      return;
    }
    if (!allowedSections(widget.profile).contains(key)) return;
    await Navigator.of(context).push(
      trackPageRoute<void>(
        context,
        builder: (_) => SectionPage(
          key: ValueKey('$key:${widget.arabic}'),
          api: widget.api,
          section: key,
          profile: widget.profile,
          back: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
    if (key == 'notifications') refreshUnread();
  }

  Future<void> recoverRequest(String id) async {
    try {
      final ok = await widget.queue!.recover(id);
      if (!mounted) return;
      if (ok) {
        await createRequest();
      } else {
        TrackToast.info(
          context,
          t(
            'أكمل المسودة الحالية قبل استرجاع الطلب',
            'Finish your current draft before restoring this request',
          ),
        );
      }
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    }
  }

  String commandLabel(Object? value) => switch (value) {
    'request' => t('طلب جديد', 'New request'),
    'preferences' => t('تفضيلات الإشعارات', 'Notifications'),
    'settings' => t('إعدادات النظام', 'System settings'),
    'local-display' => t('المظهر واللغة', 'Appearance and language'),
    _ => t('إجراء طلب', 'Request action'),
  };
  bool creatingRequest = false;
  Future<void> createRequest() async {
    final queue = widget.queue;
    if (!canCreate ||
        queue == null ||
        creatingRequest ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    creatingRequest = true;
    bool? sent;
    try {
      sent = await openRequestForm(
        context,
        widget.api,
        queue,
        project,
        widget.arabic,
      );
    } finally {
      creatingRequest = false;
    }
    if (!mounted || sent != true) return;
    final pending = await queue.items();
    if (mounted)
      TrackToast.success(
        context,
        !pending.any((row) => row['id'] == queue.lastSubmission)
            ? t('تم الإرسال', 'Submitted')
            : t('راجع قائمة الإرسال', 'Check submission queue'),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tab = navKey(active);
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final showNavigation = tabs.contains(active) && GlassScope.visible(context);
    const barHeight = 58.0;
    final selected = tabs.indexOf(tab);
    final showAdd = canCreate && widget.queue != null;
    void selectIndex(int index) {
      if (!mounted ||
          returning ||
          back.value != 0 ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      select(tabs[index]);
    }

    const blue = trackBlue;
    const tabInk = blue;
    const icons = {
      'home': (Icons.home_outlined, Icons.home),
      'requests': (Icons.description_outlined, Icons.description),
      'sections': (Icons.dashboard_outlined, Icons.dashboard),
      'account': (Icons.person_outline, Icons.person),
    };
    const symbols = {
      'home': 'house',
      'requests': 'doc.text',
      'sections': 'square.grid.2x2',
      'account': 'person.crop.circle',
    };
    return PopScope(
      canPop: previous == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !returning && showNavigation) previousTab();
      },
      child: Scaffold(
        extendBody: ios,
        primary: false,
        bottomNavigationBar: !ios && !showNavigation
            ? null
            : KeyedSubtree(
                key: const ValueKey('primaryNavigation'),
                child: ios
                    ? Offstage(
                        offstage: GlassScope.navigationCovered(context),
                        child: SafeArea(
                          top: false,
                          left: false,
                          right: false,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal:
                                  13 +
                                  max(
                                    MediaQuery.paddingOf(context).left,
                                    MediaQuery.paddingOf(context).right,
                                  ),
                              vertical: 6,
                            ),
                            child: Center(
                              heightFactor: 1,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 500,
                                ),
                                child: Directionality(
                                  textDirection: widget.arabic
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                  child: SizedBox(
                                    key: const ValueKey('iosNavigationBar'),
                                    width: double.infinity,
                                    height: barHeight,
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (showAdd) ...[
                                          GlassHeaderButton(
                                            key: const ValueKey(
                                              'iosAddRequest',
                                            ),
                                            symbol: 'plus',
                                            width: barHeight,
                                            height: barHeight,
                                            semanticLabel: t(
                                              'طلب جديد',
                                              'New request',
                                            ),
                                            onPressed: createRequest,
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Expanded(
                                          child: KeyedSubtree(
                                            key: const ValueKey('iosTabs'),
                                            child: NativeGlassNavBar(
                                              tabs: [
                                                for (final key in tabs)
                                                  NativeGlassNavBarItem(
                                                    label: labels[key]!,
                                                    symbol: symbols[key]!,
                                                    selectedSymbol:
                                                        '${symbols[key]!}.fill',
                                                  ),
                                              ],
                                              currentIndex: selected,
                                              onTap: selectIndex,
                                              tintColor: tabInk,
                                              fallback: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(40),
                                                child: BackdropFilter(
                                                  filter: ImageFilter.blur(
                                                    sigmaX: 14,
                                                    sigmaY: 14,
                                                  ),
                                                  child: Material(
                                                    shape: StadiumBorder(
                                                      side: BorderSide(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .outlineVariant,
                                                      ),
                                                    ),
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .surface
                                                        .withValues(alpha: .72),
                                                    child: Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        for (final key in tabs)
                                                          Expanded(
                                                            child: Semantics(
                                                              selected:
                                                                  key == tab,
                                                              button: true,
                                                              child: InkWell(
                                                                key: ValueKey(
                                                                  'iosTab:$key',
                                                                ),
                                                                onTap: () =>
                                                                    select(key),
                                                                child: Center(
                                                                  child: FittedBox(
                                                                    fit: BoxFit
                                                                        .scaleDown,
                                                                    child: Column(
                                                                      mainAxisSize:
                                                                          MainAxisSize
                                                                              .min,
                                                                      children: [
                                                                        Icon(
                                                                          key ==
                                                                                  tab
                                                                              ? icons[key]!.$2
                                                                              : icons[key]!.$1,
                                                                          size:
                                                                              20,
                                                                          color:
                                                                              key ==
                                                                                  tab
                                                                              ? tabInk
                                                                              : Theme.of(
                                                                                  context,
                                                                                ).colorScheme.onSurfaceVariant,
                                                                        ),
                                                                        const SizedBox(
                                                                          height:
                                                                              2,
                                                                        ),
                                                                        Text(
                                                                          labels[key]!,
                                                                          maxLines:
                                                                              1,
                                                                          style: TextStyle(
                                                                            fontSize:
                                                                                10,
                                                                            color:
                                                                                key ==
                                                                                    tab
                                                                                ? tabInk
                                                                                : Theme.of(
                                                                                    context,
                                                                                  ).colorScheme.onSurfaceVariant,
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    : SafeArea(
                        top: false,
                        child: Center(
                          heightFactor: 1,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 540),
                            margin: const EdgeInsets.fromLTRB(13, 4, 13, 8),
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                              borderRadius: BorderRadius.circular(27),
                            ),
                            child: Row(
                              children: [
                                for (final key in tabs)
                                  Expanded(
                                    child: Semantics(
                                      selected: key == tab,
                                      button: true,
                                      child: Material(
                                        color: key == tab
                                            ? blue
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(20),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          onTap: () => select(key),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 9,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  icons[key]!.$1,
                                                  size: 24,
                                                  color: key == tab
                                                      ? Colors.white
                                                      : null,
                                                ),
                                                FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    labels[key]!,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w400,
                                                      color: key == tab
                                                          ? Colors.white
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
        floatingActionButton:
            showNavigation && !ios && canCreate && widget.queue != null
            ? FloatingActionButton(
                onPressed: createRequest,
                tooltip: widget.arabic ? 'طلب جديد' : 'New request',
                child: const Icon(Icons.add_rounded),
              )
            : null,
        body: BackDrag(
          begin: () =>
              ios &&
              previous != null &&
              !returning &&
              ModalRoute.of(context)!.isCurrent,
          update: (dx) => back.value = dx,
          finish: finishTab,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final key in [
                  ...visited.where((key) => key != active),
                  active,
                ])
                  AnimatedBuilder(
                    key: ValueKey(key),
                    animation: back,
                    child: TickerMode(
                      enabled: key == active,
                      child: IgnorePointer(
                        ignoring: key != active,
                        child: Scaffold(
                          appBar: key == 'account'
                              ? null
                              : TrackHeader(
                                  api: widget.api,
                                  home: key == 'home',
                                  homeSummary:
                                      key == 'home' && hasStats && !compactHome
                                      ? homeStats()
                                      : null,
                                  primary: true,
                                  title: key == 'home'
                                      ? widget.profile['name']
                                      : (labels[key] ?? key),
                                  account: () => select('account'),
                                  onRequest: (id) => openRequestDetail(
                                    context,
                                    widget.api,
                                    id,
                                  ),
                                  notifications:
                                      navigation.contains('notifications')
                                      ? () => open('notifications')
                                      : null,
                                  unreadCount: unreadCount,
                                ),
                          body: pageBody(key),
                        ),
                      ),
                    ),
                    builder: (_, child) {
                      final dx = back.value;
                      final behind = key == previous && dx != 0;
                      return Offstage(
                        offstage: key != active && !behind,
                        child: FractionalTranslation(
                          translation: Offset(
                            behind ? -.30 * dx.sign * (1 - dx.abs()) : dx,
                            0,
                          ),
                          child: child,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get compactHome =>
      MediaQuery.sizeOf(context).height < 620 ||
      MediaQuery.textScalerOf(context).scale(14) > 18;
  Widget pageBody(String key) => switch (key) {
    'account' => widget.account,
    'sections' => _sectionsBody(),
    'requests' => RequestsList(
      key: ValueKey((project, requestSources(navigation).join(','))),
      sources: requestSources(navigation),
      api: widget.api,
      project: project,
      active: active == 'requests',
      arabic: widget.arabic,
      open: (id) => openRequestDetail(context, widget.api, id),
    ),
    'home' => home(),
    _ => const SizedBox.shrink(),
  };

  Widget _sectionsBody() {
    final child = SectionDirectory(
      profile: widget.profile,
      arabic: widget.arabic,
      open: open,
    );
    return child;
  }

  Widget homeStats() {
    final stats = dashboard?['stats'] as Map?;
    final white = Colors.white;

    Widget statCard(String key, String label, IconData icon) => Expanded(
      child: Container(
        height: 104,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: headerBadge,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(width: .7, color: white.withValues(alpha: .36)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 26, color: white),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FittedBox(
                alignment: AlignmentDirectional.centerEnd,
                fit: BoxFit.scaleDown,
                child: Text(
                  latinDigits(stats?[key]?.toString() ?? '—'),
                  style: TextStyle(
                    color: white,
                    fontSize: 36,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 14),
        child: Column(
          children: [
            Row(
              children: [
                statCard(
                  'open',
                  t('مفتوحة', 'Open'),
                  Icons.folder_open_outlined,
                ),
                const SizedBox(width: 12),
                statCard(
                  'waiting',
                  t('بانتظار إجراء', 'Pending'),
                  Icons.hourglass_empty_outlined,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                statCard(
                  'overdue',
                  t('متأخرة', 'Overdue'),
                  Icons.event_busy_outlined,
                ),
                const SizedBox(width: 12),
                statCard(
                  'complete',
                  t('مكتملة', 'Completed'),
                  Icons.check_circle_outline,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget home() {
    final palette = Theme.of(context).colorScheme;
    const blue = trackBlue;
    final latest = dashboard?['latest'] as List?;
    final direction = widget.arabic ? TextDirection.rtl : TextDirection.ltr;
    return RefreshIndicator(
      onRefresh: () => loadHome(force: true),
      child: Directionality(
        textDirection: direction,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(context).bottom + 86,
          ),
          children: [
            if (compactHome && hasStats)
              ColoredBox(
                color: Theme.of(context).appBarTheme.backgroundColor ?? blue,
                child: homeStats(),
              ),
            if (issue.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: refreshHome,
                  child: Text(t('إعادة المحاولة', 'Retry')),
                ),
              ),
            if (widget.queue != null)
              FutureBuilder<List<Map<String, Object?>>>(
                future: widget.queue!.items(),
                builder: (ctx, state) => Column(
                  children: [
                    for (final row in state.data ?? <Map<String, Object?>>[])
                      ListTile(
                        leading: const Icon(Icons.sync),
                        title: Text(
                          [
                            commandLabel(row['command']),
                            if (row['reference'] != null)
                              row['reference'].toString(),
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          row['issue']?.toString() ??
                              t('بانتظار الإرسال', 'Waiting to send'),
                        ),
                        trailing: row['issue'] == null
                            ? null
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (row['command'] == 'request' && canCreate)
                                    IconButton(
                                      tooltip: t(
                                        'استرجاع كمسودة',
                                        'Restore draft',
                                      ),
                                      icon: const Icon(Icons.restore),
                                      onPressed: () =>
                                          recoverRequest(row['id'] as String),
                                    ),
                                  IconButton(
                                    tooltip: t('حذف', 'Discard'),
                                    icon: const Icon(Icons.close),
                                    onPressed: () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (c) => AlertDialog(
                                          title: Text(
                                            t(
                                              'حذف العملية من الجهاز؟',
                                              'Discard this queued change?',
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, false),
                                              child: Text(t('إلغاء', 'Cancel')),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, true),
                                              child: Text(t('حذف', 'Discard')),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok != true || !mounted) return;
                                      await widget.queue!.discard(
                                        row['id'] as String,
                                      );
                                      queueChanged();
                                    },
                                  ),
                                ],
                              ),
                      ),
                  ],
                ),
              ),
            if (latest != null) ...[
              const SizedBox(height: 28),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      t('أحدث الطلبات', 'Recent requests'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (navigation.contains('requests'))
                    Material(
                      color: blue.withValues(
                        alpha: palette.brightness == Brightness.dark ? .2 : .07,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => select('requests'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.tune_rounded, size: 16, color: blue),
                              const SizedBox(width: 6),
                              Text(
                                t('كل الطلبات', 'All requests'),
                                style: TextStyle(
                                  color: blue,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              for (final item in latest.whereType<Map>().take(5))
                RequestListRow(
                  item: item,
                  arabic: widget.arabic,
                  open: (id) => openRequestDetail(context, widget.api, id),
                ),
              if (latest.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text(t('لا توجد طلبات', 'No requests'))),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
