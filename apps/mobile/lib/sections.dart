import 'document_tools.dart';
import 'track_widgets.dart';
import 'catalog_controls.dart';
import 'resource_editor.dart';
import 'request_operation.dart';
import 'track_header.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'section_labels.dart';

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
          color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: .055),
          borderRadius: BorderRadius.circular(18),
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
  int? statusFilter;
  late List<int> statuses = departmentStatuses[widget.section] ?? [];
  final pendingActivation = <String, bool>{};
  bool get tabular =>
      ['projects', 'boq', 'materials', 'units'].contains(keyName);
  Map<String, String> get filters => {
    if (statusFilter != null) 'status': statusFilter.toString(),
    for (final e in catalogFilters.entries) e.key: e.value['id'],
  };
  String projectName = '';
  String query = '', error = '';
  String? next;
  bool busy = false;
  int generation = 0;
  String t(String ar, String en) => widget.api.locale == 'ar' ? ar : en;
  String get selectedProject => widget.api.project.value.id;
  String get keyName => widget.section;
  String get title =>
      (widget.api.locale == 'ar' ? sectionArabic : sectionEnglish)[keyName]!;
  bool get report => keyName == 'reports' && selectedProject.isNotEmpty;
  @override
  void initState() {
    super.initState();
    widget.api.project.addListener(changed);
    load();
  }

  void changed() {
    catalogFilters = {};
    load();
  }

  @override
  void dispose() {
    widget.api.project.removeListener(changed);
    super.dispose();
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
          await widget.api.call('/api/commands', {
            'command': 'notification-read',
            'data': {'id': row['id']},
          });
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
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: TrackHeader(
              api: widget.api,
              title: rowTitle(row),
              afterChange: () => Navigator.pop(ctx),
            ),
            body: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                ...fields(row),
                if (canWrite(true) &&
                    row['is_owner'] != true &&
                    row['owner_role'] != true)
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      editResource(row);
                    },
                    child: Text(t('تعديل', 'Edit')),
                  ),
              ],
            ),
          ),
        ),
      );
    }
  }

  bool get canExport {
    final module = {'materials': 'boq', 'units': 'boq'}[keyName] ?? keyName;
    return (widget.profile['permissions'] as List? ?? []).contains(
          '$module.export',
        ) &&
        (keyName != 'reports' || report);
  }

  Future<void> importCatalog() async {
    if (selectedProject.isEmpty) await chooseProject(context, widget.api);
    if (!mounted || selectedProject.isEmpty) return;
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => ImportBoq(api: widget.api)));
    if (saved == true && mounted) {
      await load();
      if (mounted)
        TrackToast.success(context, t('تم الاستيراد بنجاح', 'Imported successfully'));
    }
  }

  Future<void> printReport() async {
    final selected = selectedProject, name = projectName;
    final data = [...rows];
    var cursor = next;
    try {
      while (cursor != null) {
        final res = await widget.api.call(
          Uri(
            path: '/api/v1/pages/reports',
            queryParameters: {'project': selected, 'cursor': cursor},
          ).toString(),
        );
        if (!mounted || selectedProject != selected) return;
        data.addAll((res['data']['items'] as List).cast<Map>());
        cursor = res['data']['next'];
      }
      if (!mounted) return;
      await printDocument(context, widget.api, title, [
        name,
        t(
          'المادة · الوحدة · المخصص · المطلوب · المستلم',
          'Material · Unit · Allocated · Requested · Received',
        ),
        for (final r in data)
          [
            r['name'],
            r['unit_name'],
            r['allocated'],
            r['requested'],
            r['received'],
          ].where((v) => v != null).join(' · '),
      ]);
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
      modal: tabular,
    );
    final saved = tabular
        ? await showDialog<Map>(context: context, builder: (_) => editor)
        : await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => editor),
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
    if (pendingActivation.containsKey(id)) return;
    setState(() => pendingActivation[id] = nextValue);
    try {
      await widget.api.call('/api/commands', {
        'command': 'activation',
        'data': {
          'resource': resourceCommands[keyName],
          'id': id,
          'active': nextValue,
        },
      });
      if (mounted)
        TrackToast.success(
          context,
          nextValue
              ? t('تم تفعيل العنصر', 'Item activated')
              : t('تم إيقاف العنصر', 'Item deactivated'),
        );
      if (mounted) await load(force: true);
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => pendingActivation.remove(id));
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
                cell(row['name']),
                DataCell(
                  Switch(
                    value:
                        pendingActivation[row['id']] ??
                        (project
                            ? row['archived'] != true
                            : row['active'] == true),
                    activeTrackColor: trackGreen,
                    onChanged: edit && !pendingActivation.containsKey(row['id'])
                        ? (v) => setRowActive(row, v)
                        : null,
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
              : latinDigits(value.toString()),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TrackHeader(api: widget.api, title: title, back: widget.back),
    floatingActionButton: canWrite(false)
        ? FloatingActionButton(
            onPressed: () => editResource(),
            tooltip: t('إضافة', 'Add'),
            child: const Icon(Icons.add),
          )
        : null,
    body: RefreshIndicator(
      onRefresh: () => load(force: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: tabular ? 3 : rows.length + 2,
        itemBuilder: (_, i) {
          if (i == 0)
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    if (['boq', 'materials'].contains(keyName))
                      Builder(
                        builder: (anchor) => TextButton.icon(
                          icon: const Icon(Icons.filter_list_rounded, size: 18),
                          label: Text(
                            t('تصفية', 'Filter') +
                                (catalogFilters.isEmpty
                                    ? ''
                                    : ' (' +
                                          catalogFilters.length.toString() +
                                          ')'),
                          ),
                          onPressed: () async {
                            final result =
                                await anchoredPanel<Map<String, Map>>(
                                  anchor,
                                  CatalogFilters(
                                    api: widget.api,
                                    initial: catalogFilters,
                                    materials: keyName == 'materials',
                                  ),
                                );
                            if (result != null && mounted) {
                              catalogFilters = result;
                              load();
                            }
                          },
                        ),
                      ),
                    if (keyName == 'boq' && canWrite(false))
                      TextButton.icon(
                        onPressed: importCatalog,
                        icon: const Icon(Icons.upload_file),
                        label: Text(t('استيراد', 'Import')),
                      ),
                    if (canExport)
                      TextButton.icon(
                        icon: const Icon(Icons.download),
                        label: Text(t('تصدير CSV', 'Export CSV')),
                        onPressed: () => saveDownload(
                          context,
                          widget.api,
                          Uri(
                            path: report
                                ? '/api/reports/export'
                                : '/api/export',
                            queryParameters: {
                              if (!report) 'resource': keyName,
                              if (selectedProject.isNotEmpty)
                                'project': selectedProject,
                              if (query.isNotEmpty) 'q': query,
                            },
                          ),
                          'beyond-$keyName.csv',
                          'text/csv',
                        ),
                      ),
                    if (report && canExport && !busy && error.isEmpty)
                      IconButton(
                        onPressed: printReport,
                        icon: const Icon(Icons.print),
                        tooltip: t('طباعة', 'Print'),
                      ),
                  ],
                ),
                report
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            projectName,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (summary.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final (label, key) in [
                                  (t('الطلبات', 'Requests'), 'request_count'),
                                  (t('الاستلام', 'Receipts'), 'receipt_count'),
                                  (t('المواد', 'Materials'), 'materials'),
                                ])
                                  Chip(label: Text('$label  ${summary[key]}')),
                              ],
                            ),
                        ],
                      )
                    : LiveSearch(
                        initialQuery: query,
                        label: t('بحث', 'Search'),
                        changed: (v) {
                          query = v;
                          load();
                        },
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
            );
          if (tabular && i == 1) return catalogTable();
          if (i == (tabular ? 2 : rows.length + 1)) {
            if (busy) return const SizedBox.shrink();
            if (error.isNotEmpty)
              return TextButton(
                onPressed: () => load(more: rows.isNotEmpty),
                child: Text(t('إعادة المحاولة', 'Retry')),
              );
            if (next != null)
              return TextButton(
                onPressed: () => load(more: true),
                child: Text(t('عرض المزيد', 'Load more')),
              );
            if (rows.isEmpty)
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(t('لا توجد نتائج', 'No results'))),
              );
            return const SizedBox.shrink();
          }
          final row = rows[i - 1];
          final subtitle = [
            row['project_name'],
            row['number'] == null ? row['code'] : null,
            row['role_name'],
            row['unit_name'],
            if (keyName == 'audit') row['user_name'],
            if (keyName == 'notifications') row['number'],
            if (report)
              t('المطلوب', 'Requested') +
                  ' ' +
                  latinDigits(row['requested'].toString()),
          ].where((v) => v != null && v != '').join(' · ');
          return ListTile(
            leading: Icon(sectionIcons[keyName]),
            title: Text(rowTitle(row)),
            subtitle: subtitle.isEmpty ? null : Text(latinDigits(subtitle)),
            trailing: row['status'] is int
                ? SizedBox(
                    width: 112,
                    child: StatusBadge(
                      row['status'],
                      widget.api.locale == 'ar',
                      compact: true,
                    ),
                  )
                : const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => select(row),
          );
        },
      ),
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
  if (!await prepareNavigation(context, api, ['/api/requests/$id']) ||
      !context.mounted)
    return;
  await Navigator.of(context).push(
    MaterialPageRoute(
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
            FilledButton(
              onPressed: needsReason && reason.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(t('تأكيد', 'Confirm')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || submitting) return;
    setState(() => submitting = true);
    try {
      await widget.api.call('/api/commands', {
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
          t('تم تحديث حالة الطلب', 'Request status updated'),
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
    if (MediaQuery.sizeOf(context).width < 390) {
      return IconButton(
        tooltip: label,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
      );
    }
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> openOperation(Map request, String action, String label) async {
    if (submitting) return;
    final originalProject = widget.api.project.value.id;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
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

  Future<void> printRequest(Map request) => printDocument(
    context,
    widget.api,
    latinDigits(request['number'].toString()),
    [
      '${t('المشروع', 'Project')}: ${request['project_name'] ?? '—'}',
      '${t('مقدم الطلب', 'Requested by')}: ${request['created_by_name'] ?? '—'}',
      '${t('تاريخ الإنشاء', 'Created')}: ${displayDate(context, request['created_at'], time: true)}',
      '${t('تاريخ الحاجة', 'Required by')}: ${request['required_by'] == null ? '—' : displayDate(context, request['required_by'])}',
      '${t('الوصف', 'Description')}: ${request['notes'] ?? '—'}',
      for (var i = 0; i < (request['lines'] as List).length; i++)
        '${latinDigits((i + 1).toString())}. ${request['lines'][i]['material_name']} · ${quantityText(request['lines'][i]['quantity'])} ${request['lines'][i]['unit_name'] ?? ''}',
      for (final event in request['history']['items'] as List)
        [
          status(event['to_status']),
          event['user_name'],
          displayDate(context, event['created_at'], time: true),
          event['note'],
        ].where((value) => value != null && value != '').join(' · '),
    ],
  );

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
    if (primaryAction == null && !reject) return const SizedBox.shrink();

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
            color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .55),
            width: .6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 8),
          child: Row(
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
              if (primaryAction != null && reject) const SizedBox(width: 10),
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
          final number = request?['number']?.toString() ??
              t('تفاصيل الطلب', 'Request details');
          return TrackHeader(
            api: widget.api,
            title: number,
            selectable: false,
            back: widget.close,
            titleContent: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    latinDigits(number),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('طباعة الطلب', 'Print request'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.print_outlined),
                  onPressed: request == null ? null : () => printRequest(request),
                ),
              ],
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
        if (!s.hasData) return const SizedBox.shrink();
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
                          : () => transition(
                              r,
                              t('تعليق', 'Hold'),
                              13,
                              true,
                            ),
                    ),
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
                      color: Theme.of(ctx).colorScheme.onSurface.withValues(
                        alpha: .065,
                      ),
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
              if (['submit', 'returnPricing', 'cancel', 'restore'].any(
                (key) => actions[key] == true,
              )) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (key, label, target, reason) in [
                      ('submit', t('إرسال', 'Submit'), 12, false),
                      (
                        'returnPricing',
                        t('إرجاع للمشتريات', 'Return to procurement'),
                        2,
                        true,
                      ),
                      ('cancel', t('إلغاء الطلب', 'Cancel request'), 8, true),
                      ('restore', t('استعادة', 'Restore'), 0, false),
                    ])
                      if (actions[key] == true)
                        OutlinedButton(
                          onPressed: submitting
                              ? null
                              : () => transition(r, label, target, reason),
                          child: Text(label),
                        ),
                  ],
                ),
              ],
              for (final action in {
                'technicalReview': t('مراجعة المواد', 'Technical review'),
                'quotations': t('تسجيل عرض السعر', 'Quotation'),
                'payment': t('تسجيل الدفع', 'Record payment'),
                'invoice': t('إرفاق الفاتورة', 'Attach invoice'),
                'receive': t('استلام المواد', 'Receive materials'),
              }.entries)
                if (actions[action.key] == true)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: submitting
                          ? null
                          : () => openOperation(r, action.key, action.value),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                      label: Text(action.value),
                    ),
                  ),
              for (final f in r['files'] ?? [])
                ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(f['name']),
                  onTap: () async {
                    try {
                      await widget.api.openAttachment(f['id']);
                    } catch (e) {
                      if (context.mounted) TrackToast.error(context, e.toString());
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
                              if (event['from_status'] != null &&
                                  event['from_status'] != event['to_status'])
                                Text(
                                  t('الحالة السابقة', 'Previous status') +
                                      ' · ' +
                                      status(event['from_status']),
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              Text(
                                [
                                  latinDigits(
                                    (event['user_name'] ??
                                            t('النظام', 'System'))
                                        .toString(),
                                  ),
                                  displayDate(
                                    ctx,
                                    event['created_at'],
                                    time: true,
                                  ),
                                ].join(' · '),
                              ),
                              if ((event['note'] ?? '') != '')
                                Text(
                                  latinDigits(event['note'].toString()),
                                ),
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
                            child: CircularProgressIndicator(strokeWidth: 2),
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
