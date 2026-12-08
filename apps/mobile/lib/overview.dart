import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'request_form.dart';
import 'requests_list.dart';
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
      TrackToast.success(
        context,
        pending.isEmpty
            ? t('تم الإرسال', 'Submitted')
            : t('راجع قائمة الإرسال', 'Check submission queue'),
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
                homeSummary: active == 'home' && hasStats ? homeStats() : null,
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
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: SizedBox(
                        width: double.infinity,
                        child: Directionality(
                          textDirection: widget.arabic
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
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
                                  actionButton:
                                      canCreate && widget.queue != null
                                      ? TabBarActionButton(
                                          symbol: 'plus',
                                          onTap: createRequest,
                                        )
                                      : null,
                                  tintColor:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xffb5d6ff)
                                      : blue,
                                  fallback: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            40,
                                          ),
                                          child: BackdropFilter(
                                            filter: ImageFilter.blur(
                                              sigmaX: 14,
                                              sigmaY: 14,
                                            ),
                                            child: NavigationBar(
                                              backgroundColor: Theme.of(context)
                                                  .colorScheme
                                                  .surface
                                                  .withValues(alpha: .35),
                                              surfaceTintColor:
                                                  Colors.transparent,
                                              elevation: 0,
                                              selectedIndex: selected,
                                              onDestinationSelected: selectIndex,
                                              destinations: [
                                                for (final key in tabs)
                                                  NavigationDestination(
                                                    icon: Icon(icons[key]!.$1),
                                                    selectedIcon: Icon(
                                                      icons[key]!.$2,
                                                    ),
                                                    label: labels[key]!,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (canCreate && widget.queue != null) ...[
                                        const SizedBox(width: 10),
                                        _FallbackGlassAction(
                                          onPressed: createRequest,
                                          arabic: widget.arabic,
                                        ),
                                      ],
                                    ],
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
            ? _FallbackGlassAction(
                onPressed: createRequest,
                arabic: widget.arabic,
              )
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

  Widget homeStats() {
    final stats = dashboard?['stats'] as Map?;
    final white = Colors.white;

    Widget statCard(String key, String label, IconData icon) => Expanded(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: 104,
            padding: const EdgeInsetsDirectional.fromSTEB(13, 11, 13, 10),
            decoration: BoxDecoration(
              color: white.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: white.withValues(alpha: .28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: white.withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 19, color: white),
                    ),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        latinDigits(stats?[key]?.toString() ?? '—'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          height: 1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: white.withValues(alpha: .94),
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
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
                statCard('open', t('مفتوحة', 'Open'), Icons.folder_open_outlined),
                const SizedBox(width: 12),
                statCard(
                  'waiting',
                  t('بانتظار إجراء', 'Pending'),
                  Icons.hourglass_top_rounded,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                statCard('overdue', t('متأخرة', 'Overdue'), Icons.event_busy_outlined),
                const SizedBox(width: 12),
                statCard('complete', t('مكتملة', 'Completed'), Icons.task_alt_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget home() {
    final palette = Theme.of(context).colorScheme;
    final blue = palette.brightness == Brightness.dark
        ? const Color(0xff92baff)
        : const Color(0xff0759ea);
    final latest = dashboard?['latest'] as List?;
    final direction = widget.arabic ? TextDirection.rtl : TextDirection.ltr;
    final borderColor = palette.onSurface.withValues(alpha: .09);

    String requestDate(dynamic value) {
      final parsed = DateTime.tryParse(value?.toString() ?? '');
      if (parsed == null) return '—';
      final date = parsed.toLocal();
      return latinDigits(
        '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day}',
      );
    }

    Widget requestRow(Map item) => Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => openRequestDetail(context, widget.api, item['id']),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 8),
            child: Row(
              children: [
                Expanded(
                  flex: 12,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        latinDigits(item['number']?.toString() ?? '—'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'IBM Plex Sans',
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 11,
                  child: Center(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        requestDate(item['created_at']),
                        maxLines: 1,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontFamily: 'IBM Plex Sans',
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: StatusBadge(
                      item['status'],
                      widget.arabic,
                      compact: true,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Transform.flip(
                  flipX: widget.arabic,
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 11,
                    color: palette.onSurface.withValues(alpha: .42),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Widget requestColumnLabel(String text, {bool centered = false}) => Expanded(
      flex: centered ? 11 : 12,
      child: Align(
        alignment: centered
            ? Alignment.center
            : AlignmentDirectional.centerStart,
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: palette.onSurface.withValues(alpha: .62),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );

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
            MediaQuery.paddingOf(context).bottom + 104,
          ),
          children: [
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
            Container(
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(18),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    color: palette.onSurface.withValues(alpha: .035),
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 10, 12),
                    child: Row(
                      children: [
                        requestColumnLabel(t('رقم الطلب', 'Request')),
                        requestColumnLabel(t('التاريخ', 'Date'), centered: true),
                        Expanded(
                          flex: 22,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              t('الحالة', 'Status'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: palette.onSurface.withValues(alpha: .62),
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        const SizedBox(width: 11),
                      ],
                    ),
                  ),
                  for (var i = 0; i < latest.length; i++) ...[
                    requestRow(latest[i] as Map),
                    if (i < latest.length - 1)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 12,
                        endIndent: 12,
                        color: borderColor,
                      ),
                  ],
                ],
              ),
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

class _FallbackGlassAction extends StatelessWidget {
  const _FallbackGlassAction({required this.onPressed, required this.arabic});
  final VoidCallback onPressed;
  final bool arabic;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: arabic ? 'طلب جديد' : 'New request',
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
              width: 48,
              height: 48,
              child: Icon(Icons.add_rounded, color: Color(0xff0759ea)),
            ),
          ),
        ),
      ),
    ),
  );
}
