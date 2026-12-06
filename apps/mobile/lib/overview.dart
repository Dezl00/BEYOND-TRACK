import 'account_settings.dart';
import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'request_form.dart';
import 'requests_list.dart';
import 'section_labels.dart';
import 'sections.dart';
import 'submissions.dart';
import 'track_header.dart';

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

class _OverviewState extends State<Overview> {
  String active = 'home';
  final visited = {'home'};
  int intent = 0, generation = 0;
  Map<String, dynamic>? dashboard;
  String issue = '';
  String get project => widget.api.project.value.id;
  Set<String> get navigation => (widget.profile['navigation'] as List)
      .map((n) => n['key'] as String)
      .toSet();
  bool get canCreate =>
      (widget.profile['permissions'] as List).contains('requests.create');
  String t(String ar, String en) => widget.arabic ? ar : en;
  List<String> get tabs => [
    'home',
    if (navigation.contains('requests')) 'requests',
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
    warmRequests();
  }

  void warmRequests() {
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
    intent++;
    setState(() {
      dashboard = widget.api.snapshot(dashboardPath);
    });
    refreshHome();
    warmRequests();
  }

  void refreshHome() {
    unawaited(loadHome());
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
      if (mounted && revision == generation)
        setState(() {
          if (e is ApiFailure && [401, 403, 404].contains(e.status))
            dashboard = null;
          issue = e.toString();
        });
    }
  }

  @override
  void dispose() {
    widget.api.project.removeListener(projectChanged);
    widget.api.changes.removeListener(refreshHome);
    widget.queue?.removeListener(queueChanged);
    super.dispose();
  }

  Future<void> select(String key) async {
    final ticket = ++intent;
    if (active == key) return;
    if (!tabs.contains(key) && !allowedSections(widget.profile).contains(key))
      return;
    final path = key == 'home'
        ? (hasStats ? dashboardPath : null)
        : ['account', 'sections'].contains(key)
        ? null
        : sectionPath(key, project);
    if (path != null &&
        (!await prepareNavigation(context, widget.api, [path]) ||
            !mounted ||
            ticket != intent))
      return;
    setState(() {
      visited.removeWhere((item) => !tabs.contains(item));
      visited.add(key);
      active = key;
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
    final path = sectionPath(key, project);
    if (!await prepareNavigation(context, widget.api, [path]) || !mounted)
      return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SectionPage(
          key: ValueKey('$key:${widget.arabic}'),
          api: widget.api,
          section: key,
          profile: widget.profile,
          back: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }

  Future<void> createRequest() async {
    final queue = widget.queue;
    if (!canCreate || queue == null) return;
    if (project.isEmpty) await chooseProject(context, widget.api);
    if (!mounted || project.isEmpty) return;
    final sent = await openRequestForm(
      context,
      widget.api,
      queue,
      project,
      widget.arabic,
    );
    if (!mounted || sent != true) return;
    final pending = await queue.items();
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pending.isEmpty
                ? t('تم الإرسال', 'Submitted')
                : t('راجع قائمة الإرسال', 'Check submission queue'),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tab = navKey(active);
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final selected = tabs.indexOf(tab);
    void selectIndex(int index) => select(tabs[index]);
    const blue = Color(0xff0759ea);
    const symbols = {
      'home': 'house',
      'requests': 'doc.text',
      'sections': 'square.grid.2x2',
      'account': 'person.crop.circle',
    };
    const icons = {
      'home': (Icons.home_outlined, Icons.home),
      'requests': (Icons.description_outlined, Icons.description),
      'sections': (Icons.dashboard_outlined, Icons.dashboard),
      'account': (Icons.person_outline, Icons.person),
    };
    return PopScope(
      canPop: active == 'home' || active == 'notifications',
      onPopInvokedWithResult: (popped, _) {
        if (!popped) select('home');
      },
      child: Scaffold(
        appBar: active == 'account'
            ? null
            : TrackHeader(
                api: widget.api,
                home: active == 'home',
                primary: true,
                title: active == 'home'
                    ? widget.profile['name']
                    : (labels[active] ?? active),
                account: () => select('account'),
                onRequest: (id) => openRequestDetail(context, widget.api, id),
                notifications: navigation.contains('notifications')
                    ? () => select('notifications')
                    : null,
              ),
        extendBody: ios,
        bottomNavigationBar: KeyedSubtree(
          key: const ValueKey('primaryNavigation'),
          child: ios
              ? Center(
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: canCreate && widget.queue != null ? 390 : 460,
                      ),
                      child: NativeGlassNavBar(
                        tabs: [
                          for (final key in tabs)
                            NativeGlassNavBarItem(
                              label: labels[key]!,
                              symbol: symbols[key]!,
                              selectedSymbol: '${symbols[key]!}.fill',
                            ),
                        ],
                        currentIndex: selected,
                        onTap: selectIndex,
                        actionButton: canCreate && widget.queue != null
                            ? TabBarActionButton(
                                symbol: 'plus',
                                onTap: createRequest,
                              )
                            : null,
                        tintColor:
                            Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xffb5d6ff)
                            : blue,
                        fallback: SafeArea(
                          top: false,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canCreate && widget.queue != null) ...[
                                _FallbackGlassAction(onPressed: createRequest),
                                const SizedBox(width: 10),
                              ],
                              Flexible(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(40),
                                  child: BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: 14,
                                      sigmaY: 14,
                                    ),
                                    child: NavigationBar(
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .surface
                                          .withValues(alpha: 0.35),
                                      surfaceTintColor: Colors.transparent,
                                      elevation: 0,
                                      selectedIndex: selected,
                                      onDestinationSelected: selectIndex,
                                      destinations: [
                                        for (final key in tabs)
                                          NavigationDestination(
                                            icon: Icon(icons[key]!.$1),
                                            selectedIcon: Icon(icons[key]!.$2),
                                            label: labels[key]!,
                                          ),
                                      ],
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
                        border: Border.all(color: const Color(0xffd5dff1)),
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
                                  color: key == tab ? blue : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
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
                                                fontWeight: FontWeight.w400,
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
        floatingActionButton: !ios && canCreate && widget.queue != null
            ? _FallbackGlassAction(onPressed: createRequest)
            : null,
        body: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final key in visited)
                Offstage(
                  key: ValueKey(key),
                  offstage: key != active,
                  child: TickerMode(
                    enabled: key == active,
                    child: IgnorePointer(
                      ignoring: key != active,
                      child: pageBody(key),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget pageBody(String key) => switch (key) {
    'account' => widget.account,
    'sections' => _sectionsBody(),
    'requests' => RequestsList(
      key: ValueKey('$project:${widget.arabic}'),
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
    return active == 'sections'
        ? child
        : Offstage(offstage: true, child: child);
  }

  Widget home() {
    final palette = Theme.of(context).colorScheme;
    final blue = palette.brightness == Brightness.dark
        ? const Color(0xff92baff)
        : const Color(0xff0759ea);
    final fill = blue.withValues(alpha: .07);
    final names = widget.arabic ? sectionArabic : sectionEnglish;
    final stats = dashboard?['stats'] as Map?;
    final latest = dashboard?['latest'] as List?;
    final destinations = <String>{
      if (canCreate) 'new',
      for (final k in [
        'construction',
        'technical',
        'project_management',
        'procurement',
        'finance',
        'accounts',
        'receipts',
      ])
        if (navigation.contains(k)) k,
      if (navigation.contains('requests')) 'requests',
      ...allowedSections(
        widget.profile,
      ).where((k) => !['notifications', 'settings'].contains(k)),
      'sections',
      'account',
      if (navigation.contains('notifications')) 'notifications',
      'security',
    }.take(3);
    Widget shortcut(String key) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: trackBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: key == 'new'
              ? createRequest
              : key == 'security'
              ? () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AccountSettings(
                      api: widget.api,
                      section: 'security',
                      title: t('الأمان', 'Security'),
                      owner: widget.profile['is_owner'] == true,
                    ),
                  ),
                )
              : () => open(key),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                key == 'new'
                    ? Icons.add_rounded
                    : key == 'security'
                    ? Icons.security
                    : sectionIcons[key] ??
                          (key == 'account'
                              ? Icons.person_outline
                              : Icons.grid_view_rounded),
                size: 19,
              ),
              Text(
                key == 'new'
                    ? t('طلب جديد', 'New request')
                    : key == 'security'
                    ? t('الأمان', 'Security')
                    : names[key] ?? labels[key]!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
    return RefreshIndicator(
      onRefresh: () => loadHome(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          if (hasStats) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (ctx, box) {
                final cols = box.maxWidth >= 560 ? 4 : 2;
                final size = (box.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (key, label, icon) in [
                      ('open', t('مفتوحة', 'Open'), Icons.folder_open_outlined),
                      (
                        'waiting',
                        t('بانتظار إجراء', 'Waiting'),
                        Icons.hourglass_top_rounded,
                      ),
                      (
                        'overdue',
                        t('متأخرة', 'Overdue'),
                        Icons.event_busy_outlined,
                      ),
                      ('complete', t('مكتملة', 'Complete'), Icons.task_alt),
                    ])
                      Container(
                        width: size,

                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: blue.withValues(alpha: .12),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(icon, color: blue, size: 19),
                                    const Spacer(),
                                    Text(
                                      stats?[key]?.toString() ?? '—',
                                      style: Theme.of(ctx).textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                                Text(
                                  label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (issue.isNotEmpty)
              TextButton(
                onPressed: refreshHome,
                child: Text(t('إعادة المحاولة', 'Retry')),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: destinations.map(shortcut).toList(),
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
                        row['issue']?.toString() ??
                            t('بانتظار الإرسال', 'Waiting to send'),
                      ),
                      trailing: row['issue'] == null
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () async {
                                await widget.queue!.discard(
                                  row['id'] as String,
                                );
                                queueChanged();
                              },
                            ),
                    ),
                ],
              ),
            ),
          if (latest != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('أحدث الطلبات', 'Recent requests'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (navigation.contains('requests'))
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: fill,
                      foregroundColor: blue,
                    ),
                    onPressed: () => select('requests'),
                    child: Text(t('كل الطلبات', 'All requests')),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            RequestTable(
              items: latest,
              arabic: widget.arabic,
              open: (id) => openRequestDetail(context, widget.api, id),
            ),
            if (latest.isEmpty) Text(t('لا توجد طلبات', 'No requests')),
          ],
        ],
      ),
    );
  }
}

class _FallbackGlassAction extends StatelessWidget {
  const _FallbackGlassAction({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'New request',
    child: ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .48),
          shape: CircleBorder(
            side: BorderSide(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: .14),
            ),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: const SizedBox(
              width: 52,
              height: 52,
              child: Icon(Icons.add_rounded, color: Color(0xff0759ea)),
            ),
          ),
        ),
      ),
    ),
  );
}
