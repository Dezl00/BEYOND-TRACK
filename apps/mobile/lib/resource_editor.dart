import 'option_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'track_header.dart';
import 'track_widgets.dart';
import 'section_labels.dart';

const resourceCommands = {
  'projects': 'project',
  'boq': 'boq',
  'materials': 'material',
  'suppliers': 'supplier',
  'units': 'unit',
  'users': 'user',
  'roles': 'role',
};

class ResourceEditor extends StatefulWidget {
  const ResourceEditor({
    super.key,
    required this.api,
    required this.section,
    required this.profile,
    this.row,
    this.modal = false,
    this.allowEdit = true,
    this.onDelete,
    this.onSaved,
  });
  final TrackApi api;
  final String section;
  final Map profile;
  final Map? row;
  final bool modal;
  final bool allowEdit;
  final Future<void> Function()? onDelete;
  final ValueChanged<Map<String, dynamic>>? onSaved;
  @override
  State<ResourceEditor> createState() => _ResourceEditorState();
}

class _ResourceEditorState extends State<ResourceEditor> {
  final form = GlobalKey<FormState>();
  final values = <String, dynamic>{};
  bool busy = false;
  late bool editing = widget.row == null;
  String get section => widget.section;
  String t(String a, String b) => widget.api.locale == 'ar' ? a : b;
  String permissionLabel(String key) {
    final parts = key.split('.');
    if (parts.length != 2) return key;
    final module =
        (widget.api.locale == 'ar'
            ? sectionArabic
            : sectionEnglish)[parts.first] ??
        parts.first;
    const ar = {
      'view': 'عرض',
      'create': 'إنشاء',
      'edit': 'تعديل',
      'delete': 'حذف',
      'approve': 'اعتماد',
      'export': 'تصدير وطباعة',
      'manage': 'إدارة',
      'all': 'كل المشاريع',
      'view_all': 'عرض الكل',
    };
    const en = {
      'view': 'View',
      'create': 'Create',
      'edit': 'Edit',
      'delete': 'Delete',
      'approve': 'Approve',
      'export': 'Export and print',
      'manage': 'Manage',
      'all': 'All projects',
      'view_all': 'View all',
    };
    final action =
        (widget.api.locale == 'ar' ? ar : en)[parts.last] ?? parts.last;
    return '$module · $action';
  }

  @override
  void initState() {
    super.initState();
    if (section == 'users') {
      for (final resource in ['roles', 'projects'])
        widget.api
            .prepare('/api/options?resource=$resource&selectable=1')
            .catchError((_) {});
    }
    final row = widget.row ?? {};
    for (final key in [
      'id',
      'name',
      'code',
      'location',
      'client',
      'details',
      'description',
      'symbol',
      'quantity',
      'email',
      'username',
      'permissions',
      'archived',
      'active',
      'locked',
    ])
      if (row[key] != null) values[key] = row[key];
    for (final e in {
      'unitId': 'unit_id',
      'boqItemId': 'boq_item_id',
      'parentId': 'parent_id',
      'jobTitle': 'job_title',
      'projectIds': 'project_ids',
      'roleId': 'role_id',
      'otpEnabled': 'otp_enabled',
      'otpExempt': 'otp_exempt',
      'forcePasswordChange': 'force_password_change',
      'whatsappNumber': 'whatsapp_number',
      'whatsappCountryCode': 'whatsapp_country_code',
      'whatsappEnabled': 'whatsapp_enabled',
      'startDate': 'start_date',
      'endDate': 'end_date',
    }.entries)
      if (row[e.value] != null) values[e.key] = row[e.value];
    if (section == 'roles')
      values['permissions'] = List<String>.from(row['permissions'] ?? []);
    if (section == 'users')
      values['projectIds'] = List<String>.from(row['project_ids'] ?? []);
    if (section == 'boq') {
      values['level'] = row['level'] ?? 1;
      values['unitId'] = row['unit_id'];
      values['parentId'] = row['parent_id'];
      values['projectId'] = row['project_id'] ?? widget.api.project.value.id;
    }
  }

  Widget field(
    String key,
    String label, {
    bool required = true,
    bool secret = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey(key),
      initialValue: key == 'quantity'
          ? quantityText(values[key])
          : values[key]?.toString() ?? '',
      obscureText: secret,
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
          required && (v ?? '').trim().isEmpty ? t('مطلوب', 'Required') : null,
      onChanged: (v) {
        if (v.isEmpty && !required && key == 'password') {
          values.remove(key);
        } else {
          values[key] = v;
        }
      },
    ),
  );
  Future<void> lookup(
    String key,
    String resource,
    String label, {
    int? level,
    bool multi = false,
  }) async {
    final ids = multi
        ? List<String>.from(values[key] ?? [])
        : [if (values[key] != null) values[key].toString()];
    final source = await showTrackSheet<List<Map>>(
      context,
      OptionSheet(
        api: widget.api,
        resource: resource,
        title: label,
        multi: multi,
        initial: [
          for (final id in ids)
            {'id': id, 'name': names[id] ?? widget.row?['role_name'] ?? ''},
        ],
        filters: {
          if (level != null) 'level': level.toString(),
          if (['boq', 'materials'].contains(resource) &&
              widget.api.project.value.id.isNotEmpty)
            'project': widget.api.project.value.id,
        },
      ),
    );
    if (source == null || !mounted) return;
    setState(() {
      values[key] = multi
          ? source.map((r) => r['id']).toList()
          : source.firstOrNull?['id'];
      for (final row in source) names[row['id']] = row['name'];
    });
  }

  final names = <String, String>{};
  Widget selector(
    String key,
    String resource,
    String label, {
    int? level,
    bool multi = false,
  }) {
    final row = widget.row ?? {};
    final ids = multi
        ? List<String>.from(values[key] ?? [])
        : [if (values[key] != null) values[key].toString()];
    for (final p in row['projects'] ?? []) names[p['id']] = p['name'];
    final initialName = {
      'roleId': 'role_name',
      'unitId': 'unit_name',
      'boqItemId': 'boq_name',
      'parentId': 'parent_name',
    }[key];
    return ListTile(
      title: Text(label),
      subtitle: Text(
        ids
            .map(
              (id) =>
                  names[id] ??
                  (row[initialName] ?? t('محدد', 'Selected')).toString(),
            )
            .join('، '),
      ),
      trailing: const Icon(Icons.expand_more),
      onTap: () => lookup(key, resource, label, level: level, multi: multi),
    );
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await widget.api.call('/api/commands', {
        'command': resourceCommands[section],
        'data': values,
      });
      if (mounted && widget.onSaved != null) {
        widget.onSaved!(Map<String, dynamic>.of(values));
        return;
      }
      if (mounted) Navigator.pop(context, Map<String, dynamic>.of(values));
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        TrackToast.error(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = (widget.api.locale == 'ar'
        ? sectionArabic
        : sectionEnglish)[section]!;
    final action = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: busy
              ? null
              : editing
              ? save
              : () => setState(() => editing = true),
          child: Text(editing ? t('حفظ', 'Save') : t('تعديل', 'Edit')),
        ),
      ),
    );
    if (widget.modal) {
      return Material(
        color: trackSurface(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(title), trailing: const CloseButton()),
            Flexible(
              child: AbsorbPointer(absorbing: !editing, child: editor()),
            ),
            if (widget.onDelete != null)
              TextButton(
                onPressed: busy ? null : widget.onDelete,
                child: Text(t('حذف', 'Delete')),
              ),
            if (widget.allowEdit) action,
          ],
        ),
      );
    }
    return Scaffold(
      appBar: TrackHeader(
        api: widget.api,
        title: title,
        selectable: ![
          'users',
          'projects',
          'suppliers',
          'roles',
          'units',
        ].contains(section),
      ),
      body: Column(
        children: [
          Expanded(
            child: AbsorbPointer(absorbing: !editing, child: editor()),
          ),
        ],
      ),
      bottomNavigationBar: widget.allowEdit ? action : null,
    );
  }

  Widget editor() => Form(
    key: form,
    child: ListView(
      shrinkWrap: widget.modal,
      padding: const EdgeInsets.all(16),
      children: [
        field('name', t('الاسم', 'Name')),
        if (section == 'projects') ...[
          field('code', t('الكود', 'Code'), required: false),
          field('location', t('الموقع', 'Location'), required: false),
          field('client', t('العميل', 'Client'), required: false),
          for (final (key, label) in [
            ('startDate', t('تاريخ البدء', 'Start date')),
            ('endDate', t('تاريخ الانتهاء', 'End date')),
          ])
            DateField(
              label: label,
              value: values[key] ?? '',
              changed: (v) => setState(() => values[key] = v),
            ),
          field('details', t('التفاصيل', 'Details'), required: false),
          if (widget.row != null)
            GlassSwitchListTile(
              title: Text(t('أرشفة المشروع', 'Archive project')),
              value: values['archived'] == true,
              onChanged: editing && !busy
                  ? (v) => setState(() => values['archived'] = v)
                  : null,
            ),
        ],
        if (section == 'units') field('symbol', t('الرمز', 'Symbol')),
        if (section == 'boq') ...[
          DropdownButtonFormField<int>(
            initialValue: values['level'],
            items: [
              for (var i = 1; i <= 3; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text('${t('المستوى', 'Level')} $i'),
                ),
            ],
            onChanged: widget.row != null
                ? null
                : (i) => setState(() {
                    values['level'] = i;
                    values['parentId'] = null;
                    values.remove('description');
                  }),
          ),
          if (values['level'] > 1)
            selector(
              'parentId',
              'boq',
              t('البند الأب', 'Parent item'),
              level: values['level'] - 1,
            ),
          if (values['level'] == 3) ...[
            field('description', t('الوصف', 'Description')),
            selector('unitId', 'units', t('الوحدة', 'Unit')),
            field('quantity', t('الكمية', 'Quantity')),
          ],
        ],
        if (section == 'materials') ...[
          selector('boqItemId', 'boq', t('البند', 'BOQ item'), level: 3),
          field('quantity', t('الكمية', 'Quantity')),
          selector('unitId', 'units', t('الوحدة', 'Unit')),
        ],
        if (section == 'users') ...[
          field('email', t('البريد الإلكتروني', 'Email')),
          field('whatsappNumber', t('رقم الهاتف', 'Phone'), required: false),
          field(
            'whatsappCountryCode',
            t('رمز الدولة', 'Country code'),
            required: false,
          ),
          field('username', t('اسم المستخدم', 'Username')),
          field('jobTitle', t('المسمى الوظيفي', 'Job title')),
          field(
            'password',
            t('كلمة المرور', 'Password'),
            required: widget.row == null,
            secret: true,
          ),
          selector('roleId', 'roles', t('الدور', 'Role')),
          selector(
            'projectIds',
            'projects',
            t('المشاريع المسندة', 'Assigned projects'),
            multi: true,
          ),
        ],
        if (section == 'users') ...[
          for (final entry in {
            'locked': t('تعطيل الحساب', 'Disable account'),
            'otpEnabled': t('التحقق بخطوتين', 'Two-step verification'),
            'forcePasswordChange': t(
              'تغيير كلمة المرور عند الدخول',
              'Require password change',
            ),
            'whatsappEnabled': t('إشعارات واتساب', 'WhatsApp notifications'),
            if (widget.profile['is_owner'] == true)
              'otpExempt': t('إعفاء من رمز التحقق', 'Verification exemption'),
          }.entries)
            GlassSwitchListTile(
              title: Text(entry.value),
              value: values[entry.key] == true,
              onChanged: busy || !editing
                  ? null
                  : (v) => setState(() => values[entry.key] = v),
            ),
        ],
        if (widget.row != null &&
            [
              'suppliers',
              'roles',
              'units',
              'materials',
              'boq',
            ].contains(section))
          GlassSwitchListTile(
            title: Text(t('الحالة', 'Status')),
            value: values['active'] != false,
            onChanged: busy || !editing
                ? null
                : (v) => setState(() => values['active'] = v),
          ),
        if (section == 'roles')
          for (final permission in widget.profile['permissionCatalog'] ?? [])
            CheckboxListTile(
              title: Text(
                permissionLabel(permission),
                textDirection: widget.api.locale == 'ar'
                    ? TextDirection.rtl
                    : TextDirection.ltr,
              ),
              value: (values['permissions'] as List).contains(permission),
              onChanged: (v) => setState(() {
                final list = values['permissions'] as List;
                v == true ? list.add(permission) : list.remove(permission);
              }),
            ),
      ],
    ),
  );
}

class ResourceLookup extends StatefulWidget {
  const ResourceLookup({
    super.key,
    required this.api,
    required this.resource,
    required this.project,
    required this.title,
    this.level,
    this.filters = const {},
    this.onPick,
  });
  final TrackApi api;
  final String resource, project, title;
  final int? level;
  final Map<String, String> filters;
  final ValueChanged<Map>? onPick;
  @override
  State<ResourceLookup> createState() => _ResourceLookupState();
}

class _ResourceLookupState extends State<ResourceLookup> {
  final rows = <Map>[];
  String q = '', error = '';
  String? next;
  bool busy = false;
  int epoch = 0;
  Timer? debounce;
  final known = <String, Map>{};
  bool get materialSheet =>
      widget.resource == 'materials' && widget.onPick == null;
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void searchMaterials(String text) {
    final query = text.trim().toLowerCase();
    debounce?.cancel();
    epoch++;
    setState(() {
      q = text.trim();
      next = null;
      busy = true;
      error = '';
      rows
        ..clear()
        ..addAll(
          known.values.where(
            (r) => [
              r['name'],
              r['code'],
            ].any((v) => v?.toString().toLowerCase().contains(query) == true),
          ),
        );
    });
    debounce = Timer(const Duration(milliseconds: 120), load);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    final current = ++epoch;
    setState(() {
      busy = true;
      error = '';
      if (!more) {
        if (!materialSheet) rows.clear();
        next = null;
      }
    });
    try {
      final res = await widget.api.page(
        Uri(
          path: '/api/options',
          queryParameters: {
            'resource': widget.resource,
            if (widget.onPick == null) 'selectable': '1',
            ...widget.filters,
            if (q.isNotEmpty) 'q': q,
            if (widget.level != null) 'level': widget.level.toString(),
            if (widget.project.isNotEmpty &&
                ['boq', 'materials'].contains(widget.resource))
              'project': widget.project,
            if (next != null) 'cursor': next!,
          },
        ).toString(),
      );
      if (mounted && current == epoch)
        setState(() {
          final fresh = (res['items'] as List).cast<Map>();
          if (!more) rows.clear();
          rows.addAll(fresh);
          if (materialSheet)
            for (final r in fresh) {
              known[r['id'] as String] = r;
            }
          next = res['next'];
        });
    } catch (e) {
      if (mounted && current == epoch) {
        setState(() => error = e.toString());
        TrackToast.error(context, e.toString());
      }
    } finally {
      if (mounted && current == epoch) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => materialSheet
      ? materialPicker(context)
      : SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .70,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: LiveSearch(
                    initialQuery: q,
                    label: widget.api.locale == 'ar' ? 'بحث' : 'Search',
                    changed: (v) {
                      q = v;
                      load();
                    },
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (busy && rows.isEmpty)
                        const SkeletonCards(
                          layout: SkeletonLayout.options,
                          count: 3,
                        ),
                      for (final row in rows)
                        ListTile(
                          title: Text(row['name']),
                          onTap: () => widget.onPick == null
                              ? Navigator.pop(context, row)
                              : widget.onPick!(row),
                        ),
                      if (error.isNotEmpty)
                        TextButton(
                          onPressed: load,
                          child: Text(
                            widget.api.locale == 'ar'
                                ? 'إعادة المحاولة'
                                : 'Retry',
                          ),
                        ),
                      if (!busy && next != null)
                        TextButton(
                          onPressed: () => load(more: true),
                          child: Text(
                            widget.api.locale == 'ar' ? 'المزيد' : 'More',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  Widget materialPicker(BuildContext context) {
    final ar = widget.api.locale == 'ar',
        scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight:
                (MediaQuery.sizeOf(context).height * .70 -
                        MediaQuery.viewInsetsOf(context).bottom)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: searchMaterials,
                  textInputAction: TextInputAction.search,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: searchDecoration(context, ar ? 'بحث' : 'Search'),
                ),
              ),
              const SizedBox(height: 8),
              if (busy && rows.isEmpty)
                const SkeletonCards(layout: SkeletonLayout.options, count: 2),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: rows.length + 1,
                  itemBuilder: (context, i) {
                    if (i == rows.length) {
                      if (error.isNotEmpty || next != null && !busy)
                        return TextButton(
                          onPressed: () => load(more: next != null),
                          child: Text(
                            error.isNotEmpty
                                ? (ar ? 'إعادة المحاولة' : 'Retry')
                                : (ar ? 'المزيد' : 'More'),
                          ),
                        );
                      if (rows.isEmpty && !busy)
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              ar
                                  ? 'لا توجد مواد مطابقة'
                                  : 'No matching materials',
                            ),
                          ),
                        );
                      return const SizedBox.shrink();
                    }
                    final r = rows[i];
                    return ListTile(
                      leading: Icon(
                        Icons.inventory_2_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(r['name']),
                      subtitle: r['code'] == null
                          ? null
                          : Text(r['code'].toString()),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () => Navigator.pop(context, r),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
