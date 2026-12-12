import 'option_sheet.dart';
import 'document_tools.dart';
import 'track_widgets.dart';
import 'catalog_controls.dart';
import 'resource_editor.dart';
import 'request_operation.dart';
import 'track_header.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'section_labels.dart';
import 'page_motion.dart';

const sectionIcons = <String, IconData>{
  'projects': Icons.domain_outlined,
  'boq': Icons.inventory_2_outlined,
  'materials': Icons.category_outlined,
  'units': Icons.straighten,
  'requests': Icons.receipt_long_outlined,
  'construction': Icons.engineering_outlined,
  'technical': Icons.architecture,
  'project_management': Icons.assignment_outlined,
  'procurement': Icons.shopping_cart_outlined,
  'finance': Icons.price_check,
  'accounts': Icons.account_balance_outlined,
  'receipts': Icons.local_shipping_outlined,
  'reports': Icons.bar_chart,
  'suppliers': Icons.storefront_outlined,
  'users': Icons.people_outline,
  'roles': Icons.admin_panel_settings_outlined,
  'audit': Icons.history,
  'notifications': Icons.notifications_outlined,
  'settings': Icons.settings_outlined,
};
const _queues = {
  'requests',
  'construction',
  'technical',
  'project_management',
  'procurement',
  'finance',
  'accounts',
  'receipts',
};

List<String> allowedSections(Map profile) {
  final allowed = (profile['navigation'] as List)
      .map((item) => item['key'])
      .whereType<String>()
      .toSet();
  return [
    for (final key in allowed)
      if (sectionIcons.containsKey(key)) key,
    if (allowed.contains('boq')) 'materials',
    if (allowed.contains('boq') && profile['canManageUnits'] == true) 'units',
  ];
}

String sectionPath(
  String section,
  String project, {
  String query = '',
  Map<String, String> filters = const {},
  String? cursor,
}) {
  final params = {
    if (project.isNotEmpty) 'project': project,
    if (query.isNotEmpty) 'q': query,
    ...filters,
    if (cursor != null) 'cursor': cursor,
  };
  return Uri(
    path: '/api/v1/pages/$section',
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

class SectionDirectory extends StatelessWidget {
  const SectionDirectory({
    super.key,
    required this.profile,
    required this.arabic,
    required this.open,
  });
  final Map<String, dynamic> profile;
  final bool arabic;
  final ValueChanged<String> open;
  @override
  Widget build(BuildContext context) {
    final names = arabic ? sectionArabic : sectionEnglish;
    final sections = allowedSections(
      profile,
    ).where((k) => !['settings', 'notifications'].contains(k)).toList();
    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 152,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: sections.length,
      itemBuilder: (ctx, i) {
        final key = sections[i];
        return Material(
          color: trackSurface(ctx),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              width: .6,
              color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: .15),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => open(key),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(sectionIcons[key], size: 25, color: trackBlue),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    names[key]!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NotificationDateFilterSheet extends StatefulWidget {
  const _NotificationDateFilterSheet({
    required this.arabic,
    required this.preset,
    required this.dates,
    required this.title,
    required this.allLabel,
  });
  final bool arabic;
  final String preset, title, allLabel;
  final DateTimeRange? dates;
  @override
  State<_NotificationDateFilterSheet> createState() =>
      _NotificationDateFilterSheetState();
}

class _NotificationDateFilterSheetState
    extends State<_NotificationDateFilterSheet> {
  late String preset = widget.preset;
  DateTime get today {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    return DateTime(now.year, now.month, now.day);
  }

  late DateTime from =
      widget.dates?.start ?? today.subtract(const Duration(days: 6));
  late DateTime to = widget.dates?.end ?? today;
  String t(String ar, String en) => widget.arabic ? ar : en;
  ({String preset, DateTimeRange? dates}) result(String value) {
    final end = today;
    return switch (value) {
      'today' => (preset: value, dates: DateTimeRange(start: end, end: end)),
      'week' => (
        preset: value,
        dates: DateTimeRange(
          start: end.subtract(const Duration(days: 6)),
          end: end,
        ),
      ),
      'month' => (
        preset: value,
        dates: DateTimeRange(
          start: end.subtract(const Duration(days: 29)),
          end: end,
        ),
      ),
      'custom' => (preset: value, dates: DateTimeRange(start: from, end: to)),
      _ => (preset: 'all', dates: null),
    };
  }

  Future<void> choose(bool start) async {
    final date = await selectWheelDate(
      context,
      initialDate: start ? from : to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      arabic: widget.arabic,
    );
    if (date == null || !mounted) return;
    setState(() {
      if (start) {
        from = date;
        if (from.isAfter(to)) to = from;
      } else {
        to = date;
        if (to.isBefore(from)) from = to;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final options = <(String, String)>[
      ('all', widget.allLabel),
      ('today', t('اليوم', 'Today')),
      ('week', t('آخر أسبوع', 'Last 7 days')),
      ('month', t('آخر شهر', 'Last 30 days')),
      ('custom', t('فترة مخصصة', 'Custom range')),
    ];
    return Material(
      color: trackSurface(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .70,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final option in options)
                    ListTile(
                      leading: Icon(
                        preset == option.$1
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                      ),
                      title: Text(option.$2),
                      onTap: () => setState(() => preset = option.$1),
                    ),
                  if (preset == 'custom') ...[
                    ListTile(
                      title: Text(t('من', 'From')),
                      subtitle: Text(
                        displayDate(
                          context,
                          from.toIso8601String().split('T').first,
                        ),
                      ),
                      onTap: () => choose(true),
                    ),
                    ListTile(
                      title: Text(t('إلى', 'To')),
                      subtitle: Text(
                        displayDate(
                          context,
                          to.toIso8601String().split('T').first,
                        ),
                      ),
                      onTap: () => choose(false),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() {
                        preset = 'all';
                        from = today;
                        to = today;
                      }),
                      child: Text(t('إعادة ضبط', 'Reset')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, result(preset)),
                      child: Text(t('تطبيق', 'Apply')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionPage extends StatefulWidget {
  const SectionPage({
    super.key,
    required this.api,
    required this.section,
    this.profile = const {},
    this.back,
  });
  final TrackApi api;
  final String section;
  final Map profile;
  final VoidCallback? back;

  @override
  State<SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<SectionPage> {
  final rows = <Map>[];
  Map summary = const {};
  Map<String, Map> catalogFilters = {};
  final selections = <String, List<Map>>{};
  String reportProjectsQuery = '', reportItemsQuery = '';
  String lastProject = '';
  int? auditAction, auditEntity;
  bool get directory => [
    'users',
    'projects',
    'suppliers',
    'roles',
    'units',
    'audit',
  ].contains(keyName);
  DateTimeRange? notificationDates;
  String notificationDatePreset = 'all';
  bool markingAllRead = false;
  int? statusFilter;
  late List<int> statuses = departmentStatuses[widget.section] ?? [];
  final pendingActivation = <String, bool>{};
  bool get tabular => ['boq', 'materials'].contains(keyName);
  Map<String, String> get filters => {
    if (notificationDates != null) ...{
      'from': notificationDates!.start.toIso8601String().split('T').first,
      'to': notificationDates!.end.toIso8601String().split('T').first,
    },
    if (statusFilter != null) 'status': statusFilter.toString(),
    if (keyName == 'audit' && auditAction != null)
      'action': auditAction.toString(),
    if (keyName == 'audit' && auditEntity != null)
      'entity': auditEntity.toString(),
    for (final e in selections.entries)
      if (e.value.isNotEmpty) e.key: e.value.map((r) => r['id']).join(','),
  };
  String projectName = '';
  String query = '', error = '';
  String? next;
  bool busy = false;
  int generation = 0;
  String t(String ar, String en) => widget.api.locale == 'ar' ? ar : en;
  String get selectedProject => directory ? '' : widget.api.project.value.id;
  String get keyName => widget.section;
  String get title =>
      (widget.api.locale == 'ar' ? sectionArabic : sectionEnglish)[keyName]!;
  Future<void> markAllRead() async {
    final unread = rows.where((row) => row['read_at'] == null).toList();
    if (markingAllRead) return;
    setState(() => markingAllRead = true);
    try {
      await widget.api.call('/api/commands', {
        'command': 'notification-read',
        'data': <String, dynamic>{},
      });
      if (!mounted) return;
      setState(() {
        for (final row in unread) {
          row['read_at'] = DateTime.now().toUtc().toIso8601String();
        }
      });
      await load(force: true);
    } catch (error) {
      if (mounted) TrackToast.error(context, error.toString());
    } finally {
      if (mounted) setState(() => markingAllRead = false);
    }
  }

  Future<void> chooseNotificationDates() async {
    final selected =
        await showTrackSheet<({String preset, DateTimeRange? dates})>(
          context,
          _NotificationDateFilterSheet(
            arabic: widget.api.locale == 'ar',
            preset: notificationDatePreset,
            dates: notificationDates,
            title: keyName == 'notifications'
                ? t(
                    'فلترة الإشعارات حسب التاريخ',
                    'Filter notifications by date',
                  )
                : keyName == 'reports'
                ? t('فترة التقرير', 'Report period')
                : t('فترة سجل التدقيق', 'Audit date range'),
            allLabel: keyName == 'notifications'
                ? t('كل الإشعارات', 'Any time')
                : keyName == 'reports'
                ? t('كل الفترات', 'All time')
                : t('كل التواريخ', 'Any date'),
          ),
          height: .70,
        );
    if (selected == null || !mounted) return;
    setState(() {
      notificationDatePreset = selected.preset;
      notificationDates = selected.dates;
      rows.clear();
      next = null;
    });
    await load(force: true);
  }

  bool get report => keyName == 'reports' && selectedProject.isNotEmpty;
  @override
  void initState() {
    super.initState();
    lastProject = selectedProject;
    widget.api.project.addListener(changed);
    load();
    for (final resource
        in keyName == 'users' ? ['roles', 'projects'] : <String>[]) {
      widget.api.prepare('/api/options?resource=$resource').catchError((_) {});
    }
    warmCatalog();
  }

  void warmCatalog() {
    if (!tabular) return;
    for (var level = 1; level <= 3; level++) {
      widget.api
          .prepare(
            Uri(
              path: '/api/options',
              queryParameters: {
                'resource': 'boq',
                'level': level.toString(),
                if (selectedProject.isNotEmpty) 'project': selectedProject,
              },
            ).toString(),
          )
          .catchError((_) {});
    }
  }

  void changed() {
    final currentProject = selectedProject;
    if (keyName == 'reports' && currentProject != lastProject) {
      if (currentProject.isEmpty) {
        reportItemsQuery = query;
        query = reportProjectsQuery;
      } else {
        if (lastProject.isEmpty) reportProjectsQuery = query;
        query = reportItemsQuery;
      }
      lastProject = currentProject;
    }
    catalogFilters = {};
    selections.clear();
    warmCatalog();
    load();
  }

  @override
  void dispose() {
    widget.api.project.removeListener(changed);
    super.dispose();
  }

  void updateQuery(String value) {
    query = value;
    if (keyName == 'reports') {
      if (selectedProject.isEmpty) {
        reportProjectsQuery = value;
      } else {
        reportItemsQuery = value;
      }
    }
  }

  void searchTyped(String value) {
    updateQuery(value);
    generation++;
    setState(() {
      rows.clear();
      next = null;
      error = '';
      busy = true;
    });
  }

  void searchChanged(String value) {
    updateQuery(value);
    load();
  }

  String? displayedPath;
  Future<void> load({bool more = false, bool force = false}) async {
    if (more && (busy || next == null)) return;
    final version = ++generation;
    final base = sectionPath(
      keyName,
      selectedProject,
      filters: filters,
      query: query,
    );
    final path = more
        ? sectionPath(
            keyName,
            selectedProject,
            filters: filters,
            query: query,
            cursor: next,
          )
        : base;
    void apply(Map<String, dynamic> page) {
      if (!mounted || generation != version) return;
      final data = report ? page['data'] as Map : page;
      setState(() {
        if (!more) rows.clear();
        if (page['statuses'] is List)
          statuses = List<int>.from(page['statuses']);
        if (report) {
          summary = page['overview'];
          projectName = page['context']['name'];
        }
        rows.addAll((data['items'] as List).cast<Map>());
        next = data['next'];
      });
    }

    setState(() {
      busy = true;
      error = '';
      if (displayedPath != base) {
        rows.clear();
        next = null;
        summary = {};
        projectName = '';
        displayedPath = base;
      }
    });
    try {
      apply(
        await widget.api.page(path, force: force, preview: more ? null : apply),
      );
    } catch (e) {
      if (mounted && version == generation) {
        setState(() {
          if (e is ApiFailure && [401, 403, 404].contains(e.status)) {
            rows.clear();
            summary = {};
            next = null;
            projectName = '';
          }
          error = e.toString();
        });
        TrackToast.error(context, e.toString());
      }
    } finally {
      if (mounted && version == generation) setState(() => busy = false);
    }
  }

  Future<void> select(Map row) async {
    if (keyName == 'reports' && !report) {
      widget.api.project.value = (
        id: row['id'] as String,
        name: row['name'] as String,
      );
    } else if (_queues.contains(keyName) || keyName == 'notifications') {
      if (keyName == 'notifications' && row['read_at'] == null) {
        try {
          await widget.api.readNotifications([row['id'] as String]);
          row['read_at'] = DateTime.now().toUtc().toIso8601String();
        } catch (e) {
          if (mounted) TrackToast.error(context, e.toString());
        }
      }
      if (!mounted) return;
      await openRequestDetail(
        context,
        widget.api,
        row[keyName == 'notifications' ? 'request_id' : 'id'],
      );
      if (mounted) await load();
    } else if (resourceCommands.containsKey(keyName)) {
      final saved = await showTrackSheet<Map>(
        context,
        ResourceEditor(
          api: widget.api,
          section: keyName,
          profile: widget.profile,
          row: row,
          modal: true,
          allowEdit:
              canWrite(true) &&
              row['is_owner'] != true &&
              row['owner_role'] != true,
          onDelete: canDeleteRow(row)
              ? () async {
                  await remove(row);
                  if (mounted && !rows.any((item) => item['id'] == row['id']))
                    Navigator.pop(context);
                }
              : null,
        ),
        height: .70,
      );
      if (saved != null && mounted) {
        if (keyName == 'projects' && widget.api.project.value.id == row['id']) {
          widget.api.project.value = (
            id: row['id'],
            name: saved['name'] ?? row['name'],
          );
        }
        await load(force: true);
      }
    } else {
      bool editing = false;
      await showTrackSheet<void>(
        context,
        StatefulBuilder(
          builder: (ctx, update) {
            if (editing)
              return ResourceEditor(
                api: widget.api,
                section: keyName,
                profile: widget.profile,
                row: row,
                modal: true,
                onSaved: (saved) async {
                  await load(force: true);
                  if (!ctx.mounted) return;
                  final fresh = rows
                      .where((r) => r['id'] == row['id'])
                      .firstOrNull;
                  update(() {
                    if (fresh != null) {
                      row = fresh;
                      if (keyName == 'projects' &&
                          widget.api.project.value.id == row['id'])
                        widget.api.project.value = (
                          id: row['id'],
                          name: row['name'],
                        );
                    }
                    editing = false;
                  });
                },
              );
            return Column(
              children: [
                ListTile(
                  title: Text(rowTitle(row)),
                  trailing: const CloseButton(),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      ...fields(row),
                      if (canDeleteRow(row))
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xffffe8e8),
                            foregroundColor: const Color(0xffa52727),
                          ),
                          onPressed: () async {
                            await remove(row);
                            if (ctx.mounted &&
                                !rows.any((r) => r['id'] == row['id']))
                              Navigator.pop(ctx);
                          },
                          child: Text(t('حذف', 'Delete')),
                        ),
                    ],
                  ),
                ),
                if (canWrite(true) &&
                    row['is_owner'] != true &&
                    row['owner_role'] != true)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => update(() => editing = true),
                        child: Text(t('تعديل', 'Edit')),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }
  }

  bool canDeleteRow(Map row) {
    if (row['is_owner'] == true ||
        row['owner_role'] == true ||
        keyName == 'audit')
      return false;
    if (keyName == 'projects') return widget.profile['is_owner'] == true;
    final module = ['materials', 'units', 'boq'].contains(keyName)
        ? 'boq'
        : keyName;
    return (widget.profile['permissions'] as List? ?? []).contains(
      '$module.delete',
    );
  }

  bool get canExport {
    if (['users', 'roles', 'suppliers', 'units', 'audit'].contains(keyName))
      return false;
    final module = {'materials': 'boq', 'units': 'boq'}[keyName] ?? keyName;
    return (widget.profile['permissions'] as List? ?? []).contains(
          '$module.export',
        ) &&
        (keyName != 'reports' || report);
  }

  Future<void> importCatalog() async {
    if (selectedProject.isEmpty) await chooseProject(context, widget.api);
    if (!mounted || selectedProject.isEmpty) return;
    final saved = await Navigator.of(context).push<bool>(
      trackPageRoute(context, builder: (_) => ImportBoq(api: widget.api)),
    );
    if (saved == true && mounted) {
      await load();
      if (mounted)
        TrackToast.success(
          context,
          t('تم الاستيراد بنجاح', 'Imported successfully'),
        );
    }
  }

  Future<void> previewProject(BuildContext pageContext, Map project) async {
    try {
      final canList = (widget.profile['permissions'] as List? ?? []).contains(
        'requests.view',
      );
      final requests = <Map>[];
      if (canList) {
        String? cursor;
        do {
          final page = await widget.api.page(
            sectionPath('requests', project['id'], cursor: cursor),
          );
          if (!pageContext.mounted ||
              ModalRoute.of(pageContext)?.isCurrent != true)
            return;
          requests.addAll((page['items'] as List).cast<Map>());
          cursor = page['next'];
        } while (cursor != null);
      }
      if (!pageContext.mounted) return;
      final statuses = widget.api.locale == 'ar'
          ? statusesArabic
          : statusesEnglish;
      await previewDocument(
        pageContext,
        widget.api,
        project['name'],
        {
          t('الرمز', 'Code'): project['code'],
          t('الموقع', 'Location'): project['location'],
          t('العميل', 'Client'): project['client'],
          t('الحالة', 'Status'): project['archived'] == true
              ? t('مؤرشف', 'Archived')
              : t('نشط', 'Active'),
          t('تاريخ البدء', 'Start date'): displayDate(
            pageContext,
            project['start_date'],
          ),
          t('تاريخ الانتهاء', 'End date'): displayDate(
            pageContext,
            project['end_date'],
          ),
          t('التفاصيل', 'Details'): project['details'],
        },
        [
          if (canList)
            DocumentTable(
              t('طلبات المشروع', 'Project requests'),
              [
                t('رقم الطلب', 'Request'),
                t('مقدم الطلب', 'Requested by'),
                t('التاريخ', 'Created'),
                t('الحالة', 'Status'),
                t('المورد', 'Supplier'),
                t('عدد البنود', 'Items'),
              ],
              [
                for (final row in requests)
                  [
                    row['number'],
                    row['created_by_name'],
                    displayDate(pageContext, row['created_at']),
                    indexedLabel(statuses, row['status'], '—'),
                    row['supplier_name'],
                    row['line_count'],
                  ],
              ],
            ),
        ],
      );
    } catch (e) {
      if (pageContext.mounted) TrackToast.error(pageContext, e.toString());
    }
  }

  Future<void> printReport() async {
    if (busy) {
      TrackToast.error(
        context,
        t(
          'انتظر اكتمال تحميل التقرير',
          'Wait for the report to finish loading',
        ),
      );
      return;
    }
    final selected = selectedProject, name = projectName;
    final activeQuery = query;
    final activeFilters = Map<String, String>.of(filters);
    final activeGeneration = generation;
    final data = [...rows];
    var cursor = next;
    try {
      while (cursor != null) {
        final res = await widget.api.page(
          sectionPath(
            'reports',
            selected,
            query: activeQuery,
            filters: activeFilters,
            cursor: cursor,
          ),
        );
        if (!mounted ||
            selectedProject != selected ||
            generation != activeGeneration) {
          return;
        }
        data.addAll((res['data']['items'] as List).cast<Map>());
        cursor = res['data']['next'];
      }
      if (!mounted) return;
      await previewDocument(
        context,
        widget.api,
        title,
        {
          t('المشروع', 'Project'): name,
          t('الطلبات', 'Requests'): summary['request_count'],
          t('الاستلام', 'Receipts'): summary['receipt_count'],
          t('المواد', 'Materials'): summary['materials'],
        },
        [
          DocumentTable(
            t('المواد', 'Materials'),
            [
              t('المادة', 'Material'),
              t('الوحدة', 'Unit'),
              t('المخصص', 'Allocated'),
              t('المطلوب', 'Requested'),
              t('المستلم', 'Received'),
            ],
            [
              for (final r in data)
                [
                  r['name'],
                  r['unit_name'],
                  r['allocated'],
                  r['requested'],
                  r['received'],
                ],
            ],
          ),
        ],
      );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    }
  }

  bool canWrite(bool edit) {
    if (!resourceCommands.containsKey(keyName)) return false;
    final module = {'materials': 'boq', 'units': 'boq'}[keyName] ?? keyName;
    if (keyName == 'units' && widget.profile['canManageUnits'] != true)
      return false;
    return (widget.profile['permissions'] as List? ?? []).contains(
      '$module.${edit || keyName == 'units' ? 'edit' : 'create'}',
    );
  }

  Future<void> editResource([Map? row]) async {
    if (keyName == 'boq' && row == null && selectedProject.isEmpty) {
      await chooseProject(context, widget.api);
      if (!mounted || selectedProject.isEmpty) return;
    }
    final editor = ResourceEditor(
      api: widget.api,
      section: keyName,
      profile: widget.profile,
      row: row,
      modal: false,
    );
    final saved = await Navigator.push<dynamic>(
      context,
      trackPageRoute(context, builder: (_) => editor),
    );
    if (mounted && (saved == true || saved is Map)) {
      if (keyName == 'projects' &&
          row?['id'] == selectedProject &&
          saved is Map) {
        widget.api.project.value = (
          id: selectedProject,
          name: saved['name'] as String,
        );
      }
      await load(force: true);
      if (mounted)
        TrackToast.success(context, t('تم الحفظ بنجاح', 'Saved successfully'));
    }
  }

  Future<void> setRowActive(Map row, bool nextValue) async {
    final id = row['id'] as String;
    final running = pendingActivation.containsKey(id);
    setState(() => pendingActivation[id] = nextValue);
    if (running) return;
    final api = widget.api,
        resource = resourceCommands[keyName],
        session = api.session;
    final archived = keyName == 'projects';
    var confirmed = archived
        ? row['archived'] != true
        : keyName == 'users'
        ? row['locked'] != true
        : row['active'] == true;
    await WidgetsBinding.instance.endOfFrame;
    try {
      while (pendingActivation[id] != confirmed && api.session == session) {
        final desired = pendingActivation[id]!;
        await api.call('/api/commands', {
          'command': 'activation',
          'data': {'resource': resource, 'id': id, 'active': desired},
        });
        confirmed = desired;
      }
      if (mounted && api.session == session)
        TrackToast.success(
          context,
          confirmed
              ? t('تم تفعيل العنصر', 'Item activated')
              : t('تم إيقاف العنصر', 'Item deactivated'),
        );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted)
        setState(() {
          for (final current in rows.where((r) => r['id'] == id)) {
            current[archived
                ? 'archived'
                : keyName == 'users'
                ? 'locked'
                : 'active'] = archived || keyName == 'users'
                ? !confirmed
                : confirmed;
          }
          pendingActivation.remove(id);
        });
    }
  }

  Future<void> remove(Map row) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteResourceDialog(
        api: widget.api,
        resource: resourceCommands[keyName]!,
        row: row,
      ),
    );
    if (ok != true || !mounted) return;
    if (keyName == 'projects' && selectedProject == row['id'])
      widget.api.project.value = (id: '', name: '');
    await load(force: true);
    if (mounted) TrackToast.success(context, t('تم الحذف', 'Deleted'));
  }

  Widget catalogTable() {
    final project = keyName == 'projects',
        units = keyName == 'units',
        boq = keyName == 'boq';
    final edit = canWrite(true);
    final canDelete = project
        ? widget.profile['is_owner'] == true
        : (widget.profile['permissions'] as List? ?? []).contains('boq.delete');
    final columns = [
      t('الاسم', 'Name'),
      t('نشط', 'Active'),
      if (edit || canDelete) t('إجراءات', 'Actions'),
      if (!units) t('الرمز', 'Code'),
      if (project) t('الموقع', 'Location'),
      if (boq) t('القسم الأعلى', 'Parent'),
      if (keyName == 'materials') t('القسم', 'Section'),
      if (!project && !units) t('الكمية', 'Quantity'),
      if (!project) t('الوحدة', 'Unit'),
    ];
    DataCell cell(dynamic v) => DataCell(
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 160),
        child: Text(
          v?.toString().isNotEmpty == true ? v.toString() : '—',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 14,
        horizontalMargin: 8,
        dataRowMinHeight: 42,
        dataRowMaxHeight: 54,
        headingRowHeight: 36,
        headingRowColor: WidgetStatePropertyAll(
          Theme.of(context).colorScheme.onSurface.withValues(alpha: .05),
        ),
        columns: [for (final label in columns) DataColumn(label: Text(label))],
        rows: [
          for (final row in rows)
            DataRow(
              cells: [
                if (project)
                  DataCell(Text(row['name']), onTap: () => select(row))
                else
                  cell(row['name']),
                DataCell(
                  GlassSwitch(
                    value:
                        pendingActivation[row['id']] ??
                        (project
                            ? row['archived'] != true
                            : row['active'] == true),
                    onChanged: edit ? (v) => setRowActive(row, v) : null,
                  ),
                ),
                if (edit || canDelete)
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (edit)
                          IconButton(
                            tooltip: t('تعديل', 'Edit'),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => editResource(row),
                          ),
                        if (canDelete)
                          IconButton(
                            tooltip: t('حذف', 'Delete'),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => remove(row),
                          ),
                      ],
                    ),
                  ),
                if (!units) cell(row['code']),
                if (project) cell(row['location']),
                if (boq) cell(row['parent_name']),
                if (keyName == 'materials') cell(row['boq_name']),
                if (!project && !units) cell(quantityText(row['quantity'])),
                if (!project) cell(units ? row['symbol'] : row['unit_name']),
              ],
            ),
        ],
      ),
    );
  }

  Widget notificationRow(Map row) {
    final number = latinDigits(row['number'].toString());
    final status = indexedLabel(
      widget.api.locale == 'ar' ? statusesArabic : statusesEnglish,
      row['event_status'],
      '',
    );
    final title = switch ((row['type'], row['event_status'])) {
      (1, 8) => t('إلغاء طلب', 'Request cancelled'),
      (1, 13) => t('طلب معلق', 'Request on hold'),
      _ => rowTitle(row),
    };
    final details = switch (row['type']) {
      0 => t('تم إنشاء الطلب رقم ($number)', 'Request ($number) was created'),
      1 when status.isNotEmpty => t(
        'تم تغيير حالة الطلب رقم ($number) إلى ($status)',
        'Request ($number) changed to $status',
      ),
      1 => t(
        'تم تغيير حالة الطلب رقم ($number)',
        'The status of request ($number) changed',
      ),
      _ => t(
        'تأكيد استلام الطلب رقم ($number)',
        'Receipt confirmed for request ($number)',
      ),
    };
    return Column(
      children: [
        ListTile(
          title: Text(
            title,
            style: TextStyle(
              fontWeight: row['read_at'] == null
                  ? FontWeight.bold
                  : FontWeight.normal,
            ),
          ),
          subtitle: Text(
            '$details\n${displayDate(context, row['created_at'], time: true)}',
          ),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () => select(row),
        ),
        const Divider(height: 1),
      ],
    );
  }

  String rowTitle(Map r) {
    if (keyName == 'audit')
      return indexedLabel(
        widget.api.locale == 'ar' ? auditArabic : auditEnglish,
        r['action'],
        title,
      );
    if (keyName == 'notifications')
      return indexedLabel(
        widget.api.locale == 'ar' ? notificationsArabic : notificationsEnglish,
        r['type'],
        title,
      );
    return latinDigits(
      (r['number'] ?? r['name'] ?? r['code'] ?? title).toString(),
    );
  }

  Iterable<Widget> fields(Map row) sync* {
    for (final entry in {
      'name': t('الاسم', 'Name'),
      'username': t('اسم المستخدم', 'Username'),
      'whatsapp_number': t('رقم الهاتف', 'Phone'),
      'client': t('العميل', 'Client'),
      'details': t('التفاصيل', 'Details'),
      'start_date': t('تاريخ البدء', 'Start date'),
      'end_date': t('تاريخ الانتهاء', 'End date'),
      'projects': t('المشاريع', 'Projects'),
      'permissions': t('الصلاحيات', 'Permissions'),
      'diff': t('التغييرات', 'Changes'),
      'code': t('الرمز', 'Code'),
      'project_name': t('المشروع', 'Project'),
      'location': t('الموقع', 'Location'),
      'description': t('الوصف', 'Description'),
      'unit_name': t('الوحدة', 'Unit'),
      'symbol': t('الرمز', 'Symbol'),
      'quantity': t('الكمية', 'Quantity'),
      'boq_name': t('البند', 'BOQ item'),
      'email': t('البريد', 'Email'),
      'job_title': t('المسمى الوظيفي', 'Job title'),
      'role_name': t('الدور', 'Role'),
      'user_name': t('الموظف', 'Employee'),
      'ip': t('عنوان الشبكة', 'IP address'),
      'user_agent': t('الجهاز', 'Device'),
      'entity_id': t('السجل', 'Record'),
      'created_at': t('التاريخ', 'Date'),
      'allocated': t('المخصص', 'Allocated'),
      'requested': t('المطلوب', 'Requested'),
      'received': t('المستلم', 'Received'),
      'active': t('مفعّل', 'Active'),
      'archived': t('مؤرشف', 'Archived'),
    }.entries) {
      final value = row[entry.key];
      if (value == null || value == '') continue;
      yield ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(entry.value),
        subtitle: Text(
          value is bool
              ? (value ? t('نعم', 'Yes') : t('لا', 'No'))
              : value is List
              ? value.map((v) => v is Map ? v['name'] ?? v['id'] : v).join('، ')
              : entry.key.endsWith('_date') || entry.key == 'created_at'
              ? displayDate(context, value)
              : latinDigits(value.toString()),
        ),
      );
    }
  }

  Future<void> chooseFilter(
    String key,
    String label,
    String resource, {
    int? level,
  }) async {
    final result = await showTrackSheet<List<Map>>(
      context,
      OptionSheet(
        api: widget.api,
        resource: resource,
        title: label,
        multi: true,
        selectable: false,
        maxSelection: key == 'items' && keyName == 'reports' ? 30 : null,
        initial: selections[key] ?? [],
        filters: {
          if (level != null) 'level': level.toString(),
          if (level != null)
            for (final parent in catalogLevels.take(level - 1))
              if (selections[parent]?.isNotEmpty == true)
                parent: selections[parent]!.map((r) => r['id']).join(','),
          if (resource == 'boq' && selectedProject.isNotEmpty)
            'project': selectedProject,
        },
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (level != null) {
        final before = (selections[key] ?? const [])
            .map((row) => row['id'].toString())
            .toSet();
        final after = result.map((row) => row['id'].toString()).toSet();
        if (before.length != after.length || !before.containsAll(after)) {
          for (final child in catalogLevels.skip(level)) {
            selections.remove(child);
          }
        }
      }
      selections[key] = result;
    });
    load();
  }

  Widget filterButton(String label, bool active, VoidCallback onPressed) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.tune_rounded, size: 16),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        foregroundColor: scheme.onSurface,
        backgroundColor: active
            ? scheme.primary.withValues(alpha: .11)
            : scheme.surfaceContainerLow,
        side: BorderSide(
          color: active
              ? scheme.primary.withValues(alpha: .38)
              : scheme.outlineVariant,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    );
  }

  String get dateFilterLabel {
    if (notificationDates != null) {
      return '${displayDate(context, notificationDates!.start.toIso8601String().split('T').first)} – '
          '${displayDate(context, notificationDates!.end.toIso8601String().split('T').first)}';
    }
    return switch (notificationDatePreset) {
      'today' => t('اليوم', 'Today'),
      'week' => t('آخر 7 أيام', 'Last 7 days'),
      'month' => t('آخر 30 يومًا', 'Last 30 days'),
      _ => t('التاريخ', 'Date'),
    };
  }

  Future<void> chooseAuditUser() async {
    final result = await showTrackSheet<List<Map>>(
      context,
      OptionSheet(
        api: widget.api,
        resource: 'users',
        title: t('المستخدم', 'User'),
        multi: false,
        selectable: false,
        initial: selections['user'] ?? const [],
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.isEmpty) {
        selections.remove('user');
      } else {
        selections['user'] = [result.first];
      }
    });
    load();
  }

  Future<void> chooseAuditValue({required bool action}) async {
    final ar = widget.api.locale == 'ar';
    const entitiesArabic = [
      'الموظفون',
      'المشاريع',
      'جدول الكميات',
      'المواد',
      'طلبات الشراء',
      'أخرى',
      'الموردون',
      'الأدوار',
      'إدارة الطلبات',
      'الجلسات',
      'النظام',
      'الوحدات',
    ];
    const entitiesEnglish = [
      'Users',
      'Projects',
      'BOQ',
      'Materials',
      'Purchase requests',
      'Other',
      'Suppliers',
      'Roles',
      'Request administration',
      'Sessions',
      'System',
      'Units',
    ];
    final options = action
        ? (ar ? auditArabic : auditEnglish)
        : (ar ? entitiesArabic : entitiesEnglish);
    final selected = action ? auditAction : auditEntity;
    final value = await showTrackSheet<int>(
      context,
      Material(
        color: trackSurface(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  action
                      ? t('الإجراء', 'Action')
                      : t('نوع السجل', 'Record type'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    selected: selected == null,
                    title: Text(t('الكل', 'All')),
                    onTap: () => Navigator.pop(context, -1),
                  ),
                  for (var i = 0; i < options.length; i++)
                    ListTile(
                      selected: selected == i,
                      title: Text(options[i]),
                      onTap: () => Navigator.pop(context, i),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      final selectedValue = value < 0 ? null : value;
      if (action) {
        auditAction = selectedValue;
      } else {
        auditEntity = selectedValue;
      }
    });
    load();
  }

  Widget reportFilterControls() => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      filterButton(
        dateFilterLabel,
        notificationDatePreset != 'all',
        chooseNotificationDates,
      ),
      filterButton(
        t(
          'البنود ${selections['items']?.length ?? 0}',
          'Items ${selections['items']?.length ?? 0}',
        ),
        selections['items']?.isNotEmpty == true,
        () => chooseFilter('items', t('بنود التقرير', 'Report items'), 'boq'),
      ),
    ],
  );

  Widget auditFilterControls() => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      filterButton(
        selections['user']?.isNotEmpty == true
            ? selections['user']!.first['name'].toString()
            : t('المستخدم', 'User'),
        selections['user']?.isNotEmpty == true,
        chooseAuditUser,
      ),
      filterButton(
        auditAction == null
            ? t('الإجراء', 'Action')
            : (widget.api.locale == 'ar'
                  ? auditArabic
                  : auditEnglish)[auditAction!],
        auditAction != null,
        () => chooseAuditValue(action: true),
      ),
      filterButton(
        auditEntity == null
            ? t('نوع السجل', 'Record type')
            : (widget.api.locale == 'ar'
                  ? const [
                      'الموظفون',
                      'المشاريع',
                      'جدول الكميات',
                      'المواد',
                      'طلبات الشراء',
                      'أخرى',
                      'الموردون',
                      'الأدوار',
                      'إدارة الطلبات',
                      'الجلسات',
                      'النظام',
                      'الوحدات',
                    ]
                  : const [
                      'Users',
                      'Projects',
                      'BOQ',
                      'Materials',
                      'Purchase requests',
                      'Other',
                      'Suppliers',
                      'Roles',
                      'Request administration',
                      'Sessions',
                      'System',
                      'Units',
                    ])[auditEntity!],
        auditEntity != null,
        () => chooseAuditValue(action: false),
      ),
      filterButton(
        dateFilterLabel,
        notificationDatePreset != 'all',
        chooseNotificationDates,
      ),
    ],
  );

  Widget filterChip(String key, String label, String resource, {int? level}) =>
      Expanded(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 5),
          child: TextButton(
            style: TextButton.styleFrom(
              backgroundColor: selections[key]?.isNotEmpty == true
                  ? Theme.of(context).colorScheme.primary.withValues(alpha: .12)
                  : Theme.of(context).colorScheme.surfaceContainerLow,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 7),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => chooseFilter(key, label, resource, level: level),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.tune_outlined, size: 15),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label +
                        (selections[key]?.isNotEmpty == true
                            ? ' · ' + selections[key]!.length.toString()
                            : ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
              ],
            ),
          ),
        ),
      );
  Widget directoryRow(Map row) => Column(
    children: [
      InkWell(
        onTap: () => select(row),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(flex: 3, child: Text(rowTitle(row))),
              if (keyName == 'users')
                Expanded(
                  flex: 2,
                  child: Text(
                    row['role_name'] ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (keyName == 'projects')
                Expanded(
                  child: Text(
                    row['code'] ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (keyName == 'audit')
                Expanded(
                  child: Text(
                    displayDate(context, row['created_at']),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              if (keyName != 'audit')
                GlassSwitch(
                  value:
                      pendingActivation[row['id']] ??
                      (keyName == 'projects'
                          ? row['archived'] != true
                          : keyName == 'users'
                          ? row['locked'] != true
                          : row['active'] == true),
                  onChanged:
                      canWrite(true) &&
                          row['is_owner'] != true &&
                          row['owner_role'] != true
                      ? (v) => setRowActive(row, v)
                      : null,
                ),
            ],
          ),
        ),
      ),
      Divider(
        height: 1,
        thickness: .5,
        color: Theme.of(
          context,
        ).colorScheme.outlineVariant.withValues(alpha: .6),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TrackHeader(
      api: widget.api,
      title: title,
      back: widget.back,
      selectable: !directory && keyName != 'notifications',
      trailing: keyName == 'notifications'
          ? TextButton(
              style: TextButton.styleFrom(
                backgroundColor: headerBadge,
                foregroundColor: Colors.white,
              ),
              onPressed: markingAllRead ? null : markAllRead,
              child: Text(t('قراءة الكل', 'Read all')),
            )
          : canWrite(false)
          ? TextButton(
              style: TextButton.styleFrom(
                backgroundColor: headerBadge,
                foregroundColor: Colors.white,
              ),
              onPressed: () => editResource(),
              child: Text(t('إضافة', 'Add')),
            )
          : report && canExport
          ? pdfButton(t('طباعة', 'Print'), printReport)
          : null,
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            children: [
              if (keyName == 'notifications')
                Row(
                  children: [
                    Expanded(
                      child: LiveSearch(
                        key: ValueKey('search:$keyName'),
                        initialQuery: query,
                        label: t('بحث', 'Search'),
                        typed: searchTyped,
                        changed: searchChanged,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 104,
                      child: Material(
                        color: notificationDatePreset == 'all'
                            ? Theme.of(context).colorScheme.surfaceContainerLow
                            : Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: chooseNotificationDates,
                          child: SizedBox(
                            height: 44,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.calendar_today_outlined,
                                    size: 15,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      switch (notificationDatePreset) {
                                        'today' => t('اليوم', 'Today'),
                                        'week' => t('آخر أسبوع', 'Last 7 days'),
                                        'month' => t('آخر شهر', 'Last 30 days'),
                                        'custom' => t('مخصص', 'Custom'),
                                        _ => t('التاريخ', 'Date'),
                                      },
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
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
              if (keyName != 'notifications')
                LiveSearch(
                  key: ValueKey(
                    'search:$keyName:${keyName == 'reports' && selectedProject.isEmpty ? 'projects' : 'items'}',
                  ),
                  initialQuery: query,
                  label: t('بحث', 'Search'),
                  typed: searchTyped,
                  changed: searchChanged,
                ),
              if (report)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: reportFilterControls(),
                ),
              if (keyName == 'audit')
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: auditFilterControls(),
                ),
              if (keyName == 'users')
                Row(
                  children: [
                    filterChip('roles', t('الدور', 'Role'), 'roles'),
                    filterChip(
                      'projects',
                      t('المشاريع', 'Projects'),
                      'projects',
                    ),
                  ],
                ),
              if (directory)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          t('الاسم', 'Name'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (keyName == 'users')
                        Expanded(
                          flex: 2,
                          child: Text(
                            t('الدور', 'Role'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      if (keyName == 'projects')
                        Expanded(
                          child: Text(
                            t('الرمز', 'Code'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      SizedBox(
                        width: 60,
                        child: Text(
                          keyName == 'audit'
                              ? t('التاريخ', 'Date')
                              : t('الحالة', 'Status'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (tabular)
                Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      filterChip(
                        catalogLevels[i],
                        [
                          t('الرئيسي', 'Main'),
                          t('الثانوي', 'Secondary'),
                          t('الفرعي', 'Subsection'),
                        ][i],
                        'boq',
                        level: i + 1,
                      ),
                    if (canExport)
                      IconButton.filledTonal(
                        tooltip: t('تصدير', 'Export'),
                        style: IconButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLow,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          minimumSize: const Size(44, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.ios_share_outlined, size: 19),
                        onPressed: () => saveDownload(
                          context,
                          widget.api,
                          Uri(
                            path: '/api/export',
                            queryParameters: {
                              'resource': keyName,
                              if (selectedProject.isNotEmpty)
                                'project': selectedProject,
                              ...filters,
                              if (query.isNotEmpty) 'q': query,
                            },
                          ),
                          'beyond-$keyName.csv',
                          'text/csv',
                        ),
                      ),
                  ],
                ),
              if (keyName == 'boq' && canWrite(false))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: importCatalog,
                    child: Text(t('استيراد', 'Import')),
                  ),
                ),
              if (_queues.contains(keyName))
                StatusTabs(
                  statuses: statuses,
                  value: statusFilter,
                  arabic: widget.api.locale == 'ar',
                  changed: (v) {
                    statusFilter = v;
                    load();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => load(force: true),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (report) ...[
                  Text(projectName),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in {
                        t('الطلبات', 'Requests'): 'request_count',
                        t('الاستلام', 'Receipts'): 'receipt_count',
                        t('المواد', 'Materials'): 'materials',
                      }.entries)
                        Chip(
                          label: Text(
                            e.key + '  ' + (summary[e.value] ?? 0).toString(),
                          ),
                        ),
                    ],
                  ),
                ],
                if (busy && rows.isEmpty) const SkeletonCards(),
                if (tabular && rows.isNotEmpty)
                  catalogTable()
                else
                  for (final row in rows)
                    keyName == 'notifications'
                        ? notificationRow(row)
                        : directory
                        ? directoryRow(row)
                        : ListTile(
                            title: Text(rowTitle(row)),
                            subtitle: Text(
                              report
                                  ? t('المطلوب', 'Requested') +
                                        ' ' +
                                        quantityText(row['requested'])
                                  : row['project_name'] ??
                                        row['user_name'] ??
                                        '',
                            ),
                            trailing: row['status'] is int
                                ? SizedBox(
                                    width: 112,
                                    child: StatusBadge(
                                      row['status'],
                                      widget.api.locale == 'ar',
                                      compact: true,
                                    ),
                                  )
                                : null,
                            onTap: () => select(row),
                          ),
                if (error.isNotEmpty)
                  TextButton(
                    onPressed: load,
                    child: Text(t('إعادة المحاولة', 'Retry')),
                  ),
                if (!busy && rows.isEmpty && error.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(t('لا توجد نتائج', 'No results')),
                  ),
                if (!busy && next != null)
                  TextButton(
                    onPressed: () => load(more: true),
                    child: Text(t('المزيد', 'More')),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

String indexedLabel(List<String> values, dynamic index, String fallback) =>
    index is int && index >= 0 && index < values.length
    ? values[index]
    : fallback;

Future<void> openRequestDetail(
  BuildContext context,
  TrackApi api,
  String id,
) async {
  await Navigator.of(context).push(
    trackPageRoute(
      context,
      builder: (_) => RequestDetail(api: api, id: id),
    ),
  );
}

class RequestDetail extends StatefulWidget {
  const RequestDetail({
    super.key,
    required this.api,
    required this.id,

    this.close,
  });
  final TrackApi api;
  final String id;

  final VoidCallback? close;
  @override
  State<RequestDetail> createState() => _RequestDetailState();
}

class _RequestDetailState extends State<RequestDetail> {
  late Future<Map<String, dynamic>> record = fetch();
  bool submitting = false;
  final olderEvents = <Map>[];
  String? olderCursor;
  bool loadingHistory = false, loadedHistory = false, showAllHistory = false;
  int historyVersion = 0;
  Future<bool> moreHistory(String cursor) async {
    if (loadingHistory) return false;
    final version = historyVersion;
    setState(() => loadingHistory = true);
    try {
      final page = await widget.api.page(
        '/api' + path + '?cursor=' + Uri.encodeQueryComponent(cursor),
      );
      if (mounted && version == historyVersion)
        setState(() {
          olderEvents.addAll((page['history']['items'] as List).cast<Map>());
          loadedHistory = true;
          olderCursor = page['history']['next'];
        });
      return true;
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
      return false;
    } finally {
      if (mounted && version == historyVersion)
        setState(() => loadingHistory = false);
    }
  }

  String t(String a, String e) => widget.api.locale == 'ar' ? a : e;
  String status(dynamic index) => indexedLabel(
    widget.api.locale == 'ar' ? statusesArabic : statusesEnglish,
    index,
    '',
  );
  String get path => '/requests/${widget.id}';
  Future<Map<String, dynamic>> fetch({bool force = false}) async {
    try {
      return await widget.api.page('/api$path', force: force);
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
      rethrow;
    }
  }

  void refresh() => setState(() {
    olderEvents.clear();
    loadedHistory = false;
    olderCursor = null;
    showAllHistory = false;
    historyVersion++;
    loadingHistory = false;
    record = fetch(force: true);
  });
  Future<void> transition(
    Map request,
    String label,
    int target,
    bool needsReason,
  ) async {
    if (submitting) return;
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(label),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${latinDigits(request['number'].toString())} · ${status(target)}',
              ),
              if (needsReason)
                TextField(
                  maxLength: 1000,
                  decoration: InputDecoration(labelText: t('السبب', 'Reason')),
                  onChanged: (v) => update(() => reason = v.trim()),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('رجوع', 'Back')),
            ),
            SizedBox(
              width: 320,
              child: SlideToSend(
                label: target == 12 && label == t('إرسال', 'Submit')
                    ? t('اسحب لإرسال الطلب', 'Slide to submit request')
                    : t('اسحب للتأكيد: $label', 'Slide to confirm: $label'),
                busy: needsReason && reason.isEmpty,
                onSubmit: () async => Navigator.pop(ctx, true),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || submitting) return;
    setState(() => submitting = true);
    try {
      final sent = await widget.api.sendOrQueue({
        'command': 'transition',
        'data': {
          'id': widget.id,
          'version': request['version'],
          'status': target,
          'reason': reason,
        },
      });
      if (mounted)
        TrackToast.success(
          context,
          sent
              ? t('تم تحديث حالة الطلب', 'Request status updated')
              : t('بانتظار المزامنة', 'Pending sync'),
        );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted)
        setState(() {
          submitting = false;
          olderEvents.clear();
          loadedHistory = false;
          olderCursor = null;
          showAllHistory = false;
          historyVersion++;
          loadingHistory = false;
          record = fetch(force: true);
        });
    }
  }

  Future<void> toggleHistory(Map request) async {
    if (showAllHistory) {
      setState(() {
        showAllHistory = false;
        loadingHistory = false;
        historyVersion++;
      });
      return;
    }
    setState(() => showAllHistory = true);
    final version = historyVersion;
    var cursor = loadedHistory
        ? olderCursor
        : request['history']['next'] as String?;
    while (cursor != null && mounted && version == historyVersion) {
      if (!await moreHistory(cursor)) break;
      if (!mounted || version != historyVersion) break;
      cursor = olderCursor;
    }
  }

  int? approvedTarget(dynamic status) => {12: 1, 13: 1, 15: 2, 5: 16}[status];

  Widget _quickRequestAction({
    required BuildContext context,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: Theme.of(
          context,
        ).colorScheme.onSurface.withValues(alpha: .07),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 40),
      ),
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Future<void> openOperation(Map request, String action, String label) async {
    if (submitting) return;
    final originalProject = widget.api.project.value.id;
    final saved = await Navigator.of(context).push<bool>(
      trackPageRoute(
        context,
        builder: (_) => RequestOperation(
          api: widget.api,
          request: request,
          action: action,
          title: label,
        ),
      ),
    );
    if (!mounted) return;
    if (originalProject != widget.api.project.value.id) {
      (widget.close ?? () => Navigator.maybePop(context))();
    } else if (saved == true) {
      refresh();
    }
  }

  bool preparingPdf = false;
  Future<void> printRequest(Map r) async {
    if (preparingPdf) return;
    preparingPdf = true;
    try {
      final lines = r['lines'] as List;
      final prices = lines.any((l) => l['price'] != null);
      await previewDocument(
        context,
        widget.api,
        t('طلب رقم ', 'Request ') + r['number'].toString(),
        {
          t('المشروع', 'Project'): r['project_name'],
          t('تاريخ الإنشاء', 'Created'): displayDate(
            context,
            r['created_at'],
            time: true,
          ),
        },
        [
          DocumentTable(
            t('المواد المطلوبة', 'Requested materials'),
            [
              '#',
              t('المادة', 'Material'),
              t('الكمية', 'Quantity'),
              t('الوحدة', 'Unit'),
              if (prices) t('السعر', 'Price'),
            ],
            [
              for (final (i, l) in lines.indexed)
                [
                  i + 1,
                  l['material_name'],
                  quantityText(l['quantity']),
                  l['unit_name'],
                  if (prices) quantityText(l['price']),
                ],
            ],
          ),
        ],
      );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      preparingPdf = false;
    }
  }

  Widget detailLine(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final labelWidth = MediaQuery.sizeOf(context).width < 370 ? 98.0 : 112.0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: .55),
                  width: .55,
                ),
              ),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              latinDigits(value),
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  TableRow materialRow(BuildContext context, Map line, int index) {
    final scheme = Theme.of(context).colorScheme;
    return TableRow(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: .42),
            width: .55,
          ),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 10, 8, 10),
          child: Text(
            latinDigits('${index + 1}'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(latinDigits((line['material_name'] ?? '').toString())),
              if ((line['notes'] ?? '') != '')
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    latinDigits(line['notes'].toString()),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(2, 10, 2, 10),
          child: Text(
            quantityText(line['quantity']),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(2, 10, 2, 10),
          child: Text(
            latinDigits((line['unit_name'] ?? '').toString()),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget stickyActions(BuildContext context, Map request, Map actions) {
    String? primaryAction, primaryLabel;
    int? primaryTarget;
    if (actions['overage'] == true) {
      primaryAction = 'overage';
      primaryLabel = t('اعتماد التجاوز', 'Approve overage');
    } else if (actions['approvePricing'] == true) {
      primaryAction = 'approvePricing';
      primaryLabel = t('اعتماد التسعير', 'Approve pricing');
      primaryTarget = 11;
    } else if (actions['approve'] == true &&
        approvedTarget(request['status']) != null) {
      primaryAction = 'approve';
      primaryLabel = t('موافقة', 'Approve');
      primaryTarget = approvedTarget(request['status']);
    }
    final reject = actions['reject'] == true;
    final operations = {
      'technicalReview': t('مراجعة المواد', 'Technical review'),
      'quotations': t('تسجيل عرض السعر', 'Quotation'),
      'payment': t('تسجيل الدفع', 'Record payment'),
      'invoice': t('إرفاق الفاتورة', 'Attach invoice'),
      'receive': t('استلام المواد', 'Receive materials'),
    };
    if (primaryAction == null &&
        !reject &&
        ![
          ...operations.keys,
          'submit',
          'returnPricing',
          'restore',
        ].any((k) => actions[k] == true))
      return const SizedBox.shrink();

    final dark = Theme.of(context).brightness == Brightness.dark;
    final greenBackground = dark
        ? const Color(0xff183a26)
        : const Color(0xffd9f5df);
    final greenForeground = dark
        ? const Color(0xff91e2a6)
        : const Color(0xff159447);
    final redBackground = dark
        ? const Color(0xff421f23)
        : const Color(0xffffdcdc);
    final redForeground = dark
        ? const Color(0xffffa4a4)
        : const Color(0xffd93636);
    Widget actionButton({
      required String label,
      required IconData icon,
      required Color background,
      required Color foreground,
      required VoidCallback? onPressed,
    }) => FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: trackSurface(context),
        border: Border(
          top: BorderSide(
            color: Theme.of(
              context,
            ).colorScheme.outlineVariant.withValues(alpha: .55),
            width: .6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final action in operations.entries)
                if (actions[action.key] == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xffe8f0ff),
                          foregroundColor: trackBlue,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: submitting
                            ? null
                            : () => openOperation(
                                request,
                                action.key,
                                action.value,
                              ),
                        child: Text(action.value),
                      ),
                    ),
                  ),
              for (final action in [
                ('submit', t('إرسال', 'Submit'), 12, false),
                (
                  'returnPricing',
                  t('إرجاع للمشتريات', 'Return to procurement'),
                  2,
                  true,
                ),
                ('restore', t('استعادة', 'Restore'), 0, false),
              ])
                if (actions[action.$1] == true)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: submitting
                          ? null
                          : () => transition(
                              request,
                              action.$2,
                              action.$3,
                              action.$4,
                            ),
                      child: Text(action.$2),
                    ),
                  ),
              Row(
                children: [
                  if (primaryAction != null)
                    Expanded(
                      child: actionButton(
                        label: primaryLabel!,
                        icon: Icons.check_circle_rounded,
                        background: greenBackground,
                        foreground: greenForeground,
                        onPressed: submitting
                            ? null
                            : () {
                                if (primaryAction == 'overage') {
                                  openOperation(
                                    request,
                                    'overage',
                                    primaryLabel!,
                                  );
                                } else {
                                  transition(
                                    request,
                                    primaryLabel!,
                                    primaryTarget!,
                                    false,
                                  );
                                }
                              },
                      ),
                    ),
                  if (primaryAction != null && reject)
                    const SizedBox(width: 10),
                  if (reject)
                    Expanded(
                      child: actionButton(
                        label: t('رفض', 'Reject'),
                        icon: Icons.cancel_rounded,
                        background: redBackground,
                        foreground: redForeground,
                        onPressed: submitting
                            ? null
                            : () => transition(
                                request,
                                t('رفض', 'Reject'),
                                7,
                                true,
                              ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: trackSurface(context),
    appBar: PreferredSize(
      preferredSize: const Size.fromHeight(72),
      child: FutureBuilder<Map<String, dynamic>>(
        future: record,
        initialData: widget.api.snapshot('/api$path'),
        builder: (ctx, state) {
          final request = state.data;
          final number =
              request?['number']?.toString() ??
              t('تفاصيل الطلب', 'Request details');
          return TrackHeader(
            api: widget.api,
            title: number,
            selectable: false,
            back: widget.close,
            trailing: pdfButton(
              t('طباعة', 'Print'),
              request == null ? null : () => printRequest(request),
            ),
          );
        },
      ),
    ),
    bottomNavigationBar: FutureBuilder<Map<String, dynamic>>(
      future: record,
      initialData: widget.api.snapshot('/api$path'),
      builder: (ctx, state) => state.hasData
          ? stickyActions(
              ctx,
              state.requireData,
              state.requireData['actions'] as Map,
            )
          : const SizedBox.shrink(),
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: record,
      initialData: widget.api.snapshot('/api$path'),
      builder: (ctx, s) {
        if (s.hasError)
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: refresh,
                  child: Text(t('إعادة المحاولة', 'Retry')),
                ),
              ],
            ),
          );
        if (!s.hasData)
          return const Padding(
            padding: EdgeInsets.all(16),
            child: SkeletonCards(),
          );
        final r = s.requireData, actions = r['actions'] as Map;
        final history = [...(r['history']['items'] as List), ...olderEvents];
        final cursor = loadedHistory ? olderCursor : r['history']['next'];
        final visibleHistory = showAllHistory ? history : history.take(2);
        return RefreshIndicator(
          onRefresh: () async {
            refresh();
            await record;
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  SizedBox(
                    width: MediaQuery.sizeOf(ctx).width < 370 ? 112 : 128,
                    child: StatusBadge(
                      r['status'] is int ? r['status'] as int : null,
                      widget.api.locale == 'ar',
                      compact: true,
                    ),
                  ),
                  const Spacer(),
                  if (actions['hold'] == true)
                    _quickRequestAction(
                      context: ctx,
                      label: t('تعليق', 'Hold'),
                      icon: Icons.pause_circle_outline_rounded,
                      onPressed: submitting
                          ? null
                          : () => transition(r, t('تعليق', 'Hold'), 13, true),
                    ),
                  const SizedBox(width: 4),
                  if (actions['edit'] == true)
                    _quickRequestAction(
                      context: ctx,
                      label: t('تعديل', 'Edit'),
                      icon: Icons.edit_outlined,
                      onPressed: submitting
                          ? null
                          : () => openOperation(
                              r,
                              'edit',
                              t('تعديل الطلب', 'Edit request'),
                            ),
                    ),
                  if (actions['cancel'] == true)
                    PopupMenuButton<int>(
                      position: PopupMenuPosition.under,
                      offset: const Offset(0, 6),
                      constraints: const BoxConstraints(
                        minWidth: 120,
                        maxWidth: 180,
                      ),
                      color: const Color(0xffffe8e8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      enabled: !submitting,
                      icon: const Icon(Icons.more_horiz),
                      tooltip: t('خيارات الطلب', 'Request options'),
                      onSelected: (_) => transition(
                        r,
                        t('إلغاء الطلب', 'Cancel request'),
                        8,
                        true,
                      ),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 8,
                          child: Text(
                            t('إلغاء الطلب', 'Cancel request'),
                            style: const TextStyle(color: Color(0xffa52727)),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 10),
              detailLine(
                ctx,
                t('المشروع', 'Project'),
                (r['project_name'] ?? '—').toString(),
              ),
              detailLine(
                ctx,
                t('مقدم الطلب', 'Requested by'),
                (r['created_by_name'] ?? '—').toString(),
              ),
              detailLine(
                ctx,
                t('تاريخ الإنشاء', 'Created'),
                displayDate(ctx, r['created_at'], time: true),
              ),
              detailLine(
                ctx,
                t('تاريخ الحاجة', 'Required by'),
                r['required_by'] == null
                    ? '—'
                    : displayDate(ctx, r['required_by']),
              ),
              detailLine(
                ctx,
                t('الوصف', 'Description'),
                (r['notes'] ?? '').toString().isEmpty
                    ? '—'
                    : r['notes'].toString(),
                last: true,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 10),
                child: Text(
                  t('المواد المطلوبة', 'Requested materials'),
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Table(
                columnWidths: const {
                  0: FlexColumnWidth(.42),
                  1: FlexColumnWidth(3.45),
                  2: FlexColumnWidth(.78),
                  3: FlexColumnWidth(.72),
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        ctx,
                      ).colorScheme.onSurface.withValues(alpha: .065),
                    ),
                    children: [
                      for (final v in [
                        '#',
                        t('المادة', 'Material'),
                        t('الكمية', 'Quantity'),
                        t('الوحدة', 'Unit'),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 9,
                          ),
                          child: Text(
                            v,
                            textAlign: v == '#' ? TextAlign.center : null,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                  for (var i = 0; i < (r['lines'] as List).length; i++)
                    materialRow(ctx, r['lines'][i] as Map, i),
                ],
              ),
              for (final f in r['files'] ?? [])
                ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(f['name']),
                  onTap: () async {
                    try {
                      await widget.api.openAttachment(f['id']);
                    } catch (e) {
                      if (context.mounted)
                        TrackToast.error(context, e.toString());
                    }
                  },
                ),
              for (final receipt in r['receipts'] ?? [])
                ListTile(
                  leading: const Icon(Icons.local_shipping_outlined),
                  title: Text(receipt['received_by'] ?? ''),
                  subtitle: Text(receipt['notes'] ?? ''),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  t('سجل الطلب', 'Request history'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              for (final event in visibleHistory)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 18,
                        child: Column(
                          children: [
                            const SizedBox(height: 4),
                            const Icon(
                              Icons.circle,
                              size: 10,
                              color: trackBlue,
                            ),
                            Expanded(
                              child: Container(
                                width: 2,
                                color: trackBlue.withValues(alpha: .2),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            8,
                            0,
                            0,
                            16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StatusBadge(
                                event['to_status'],
                                widget.api.locale == 'ar',
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (event['user_name'] ?? t('النظام', 'System'))
                                    .toString(),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                displayDate(
                                  ctx,
                                  event['created_at'],
                                  time: true,
                                ),
                                textDirection: TextDirection.ltr,
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                              if ((event['note'] ?? '') != '')
                                Text(latinDigits(event['note'].toString())),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (history.length > 2 || cursor != null || showAllHistory)
                Center(
                  child: TextButton.icon(
                    onPressed: () => toggleHistory(r),
                    icon: loadingHistory
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: Icon(Icons.more_horiz, size: 15),
                          )
                        : Icon(
                            showAllHistory
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                          ),
                    label: Text(
                      showAllHistory
                          ? t('عرض أقل', 'Show less')
                          : t('عرض الكل', 'Show all'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
