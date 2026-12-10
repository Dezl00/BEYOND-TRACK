import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'submissions.dart';
import 'track_header.dart';
import 'resource_editor.dart';

Future<bool?> openRequestForm(
  BuildContext context,
  TrackApi api,
  SubmissionQueue queue,
  String project,
  bool arabic,
) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) =>
          RequestForm(api: api, queue: queue, project: project, arabic: arabic),
    ),
  );
}

class RequestForm extends StatefulWidget {
  const RequestForm({
    super.key,
    required this.api,
    required this.queue,
    required this.project,
    required this.arabic,
  });
  final TrackApi api;
  final SubmissionQueue queue;
  final String project;
  final bool arabic;
  @override
  State<RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<RequestForm> {
  final lines = <String, Map<String, String>>{};
  final scope = TextEditingController();
  late var project = (id: widget.project, name: widget.api.project.value.name);
  String requiredBy = '';
  bool restoreFailed = false,
      ready = false,
      busy = false,
      restored = false,
      selectedProject = false;
  String t(String ar, String en) => widget.arabic ? ar : en;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    if (restoreFailed) setState(() => restoreFailed = false);
    try {
      final data = await widget.queue.draft();
      if (!mounted) return;
      if (data != null) {
        project = (
          id: data['projectId'] as String,
          name: data['projectName'] as String,
        );
        scope.text = data['notes'];
        requiredBy = data['requiredBy'];
        for (final row in data['lines']) {
          lines[row['id']] = Map<String, String>.from(row);
        }
        restored = true;
      }
      setState(() => ready = true);
    } catch (e) {
      if (mounted) {
        setState(() => restoreFailed = true);
        TrackToast.error(context, e.toString());
      }
    }
  }

  @override
  void dispose() {
    scope.dispose();
    super.dispose();
  }

  Future<void> changeProject() async {
    final next = await pickProject(
      context,
      widget.api,
      project,
      requireProject: true,
    );
    if (next == null || next.id.isEmpty || next.id == project.id || !mounted)
      return;
    if (lines.isNotEmpty) {
      final change = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('تغيير المشروع؟', 'Change project?')),
          content: Text(
            t(
              'تخص المواد الحالية المشروع السابق. سيُحفظ نطاق الاستخدام والتاريخ عند تغيير المشروع.',
              'Changing project clears the current materials and keeps the usage scope and delivery date.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('رجوع', 'Back')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('تغيير المشروع', 'Change project')),
            ),
          ],
        ),
      );
      if (change != true || !mounted) return;
    }
    setState(() {
      project = next;
      selectedProject = true;
      lines.clear();
    });
  }

  Future<void> addMaterial() async {
    if (project.id.isEmpty) await changeProject();
    if (!mounted || project.id.isEmpty) return;
    final material = await showModalBottomSheet<Map>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: trackSurface(context),
      builder: (_) => SizedBox(height: MediaQuery.sizeOf(context).height * .58, child: ResourceLookup(
        api: widget.api,
        resource: 'materials',
        project: project.id,
        title: t('اختيار المادة', 'Choose material'),
      )),
    );
    if (material == null || !mounted) return;
    final id = material['id'] as String;
    if (lines.containsKey(id)) {
      TrackToast.info(
        context,
        t('المادة مضافة بالفعل', 'Material already added'),
      );
      return;
    }
    setState(
      () => lines[id] = {
        'id': id,
        'name': material['name'],
        'quantity': '1',
        'notes': '',
      },
    );
  }

  Future<void> leave() async {
    if (busy) return;
    if (!ready ||
        !(restored ||
            selectedProject ||
            lines.isNotEmpty ||
            scope.text.isNotEmpty ||
            requiredBy.isNotEmpty)) {
      Navigator.pop(context, false);
      return;
    }
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('مغادرة الطلب؟', 'Leave this request?')),
        content: Text(
          t(
            'ستفقد بيانات الطلب عند إلغائه. يمكنك حفظه كمسودة والعودة إليه من زر طلب جديد.',
            'Discarding removes this request. Save a draft to resume it from New request.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('إلغاء الطلب', 'Discard request')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('حفظ كمسودة', 'Save draft')),
          ),
        ],
      ),
    );
    if (save == null || !mounted) return;
    setState(() => busy = true);
    try {
      if (save) {
        await widget.queue.saveDraft({
          'projectId': project.id,
          'projectName': project.name,
          'notes': scope.text,
          'requiredBy': requiredBy,
          'lines': lines.values.toList(),
        });
        if (mounted)
          TrackToast.success(
            context,
            t('حُفظت المسودة على الجهاز', 'Draft saved on this device'),
          );
      } else {
        await widget.queue.discardDraft();
      }
      if (mounted) Navigator.pop(context, false);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        TrackToast.error(context, e.toString());
      }
    }
  }

  String quantity(Map<String, String> line) =>
      latinDigits(line['quantity'] ?? '').trim().replaceAll('٫', '.');
  Future<void> review() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    if (project.id.isEmpty ||
        scope.text.trim().isEmpty ||
        lines.isEmpty ||
        lines.values.any(
          (l) =>
              !RegExp(r'^\d{1,12}(\.\d{1,3})?$').hasMatch(quantity(l)) ||
              double.parse(quantity(l)) <= 0,
        )) {
      TrackToast.error(
        context,
        t(
          'اختر المشروع وأدخل نطاق الاستخدام ومادة بكمية صحيحة',
          'Select a project, enter the usage scope and add a material with a valid quantity',
        ),
      );
      return;
    }
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: trackSurface(context),
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .76,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    t('مراجعة الطلب', 'Review request'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.business_outlined),
                      title: Text(project.name),
                      subtitle: Text(scope.text.trim()),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined),
                      title: Text(
                        t('تاريخ التوريد المطلوب', 'Requested delivery'),
                      ),
                      subtitle: Text(
                        requiredBy.isEmpty
                            ? t('غير محدد', 'Not specified')
                            : requiredBy,
                      ),
                    ),
                    for (final line in lines.values)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(line['name']!),
                        subtitle: (line['notes'] ?? '').isEmpty
                            ? null
                            : Text(line['notes']!),
                        trailing: Text(
                          t('الكمية', 'Qty') + '  ' + quantity(line),
                        ),
                      ),
                  ],
                ),
              ),
              buttons(
                t('تأكيد الإرسال', 'Confirm submission'),
                () => Navigator.pop(ctx, true),
                t('تعديل', 'Edit'),
                () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.queue.submit({
        'projectId': project.id,
        'notes': scope.text.trim(),
        'requiredBy': requiredBy,
        'lines': [
          for (final l in lines.values)
            {
              'materialId': l['id'],
              'quantity': quantity(l),
              'notes': l['notes'] ?? '',
            },
        ],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        TrackToast.error(context, e.toString());
      }
    }
  }

  Widget buttons(
    String primary,
    VoidCallback? onPrimary,
    String secondary,
    VoidCallback? onSecondary,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: FilledButton(onPressed: onPrimary, child: Text(primary)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: onSecondary,
            child: Text(secondary),
          ),
        ),
      ],
    ),
  );

  Widget panel(Widget child) => Material(
    color: trackSurface(context),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .14),
        width: .7,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) leave();
      },
      child: Scaffold(
        appBar: TrackHeader(
          api: widget.api,
          title: t('طلب جديد', 'New request'),
          selectable: false,
          back: leave,
          trailing: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .42,
                ),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    backgroundColor: headerBadge,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: ready && !busy ? changeProject : null,
                  icon: const Icon(Icons.expand_more, size: 18),
                  label: Text(
                    project.name.isEmpty
                        ? t('اختيار المشروع', 'Choose project')
                        : project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        ),
        body: !ready
            ? Center(
                child: restoreFailed
                    ? TextButton(
                        onPressed: restore,
                        child: Text(t('إعادة المحاولة', 'Retry')),
                      )
                    : const Padding(
                        padding: EdgeInsets.all(16),
                        child: SkeletonCards(),
                      ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (restored)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        t('متابعة المسودة المحفوظة', 'Continuing saved draft'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  Text(
                    t('تفاصيل الطلب', 'Request details'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  panel(
                    Column(
                      children: [
                        TextField(
                          controller: scope,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: 2000,
                          decoration: InputDecoration(
                            labelText: t('نطاق الاستخدام', 'Usage scope'),
                            counterText: '',
                          ),
                        ),
                        DateField(
                          label: t(
                            'تاريخ التوريد المطلوب',
                            'Requested delivery',
                          ),
                          value: requiredBy,
                          changed: (v) => setState(() => requiredBy = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t('المواد المطلوبة', 'Requested materials'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: addMaterial,
                        icon: const Icon(Icons.add),
                        label: Text(t('إضافة مادة', 'Add material')),
                      ),
                    ],
                  ),
                  if (lines.isEmpty)
                    panel(
                      InkWell(
                        onTap: addMaterial,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.inventory_2_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                t(
                                  'اختر مادة من المشروع',
                                  'Choose a project material',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  for (final l in lines.values)
                    Padding(
                      key: ValueKey(l['id']),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: panel(
                        Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l['name']!,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _Quantity(
                                  value: l['quantity']!,
                                  changed: (v) => l['quantity'] = v,
                                  arabic: widget.arabic,
                                ),
                                IconButton(
                                  tooltip: t('إزالة المادة', 'Remove material'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      setState(() => lines.remove(l['id'])),
                                  icon: const Icon(Icons.close, size: 17),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              initialValue: l['notes'],
                              maxLength: 1000,
                              maxLines: 2,
                              minLines: 1,
                              onChanged: (v) => l['notes'] = v,
                              decoration: InputDecoration(
                                isDense: true,
                                counterText: '',
                                labelText: t(
                                  'ملاحظات المادة',
                                  'Material notes',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
        bottomNavigationBar: Material(
          color: trackSurface(context),
          child: SafeArea(
            top: false,
            child: buttons(
              t('إرسال', 'Submit'),
              ready && !busy ? review : null,
              t('إلغاء', 'Cancel'),
              busy ? null : leave,
            ),
          ),
        ),
      ),
    );
  }
}

class _Quantity extends StatefulWidget {
  const _Quantity({
    required this.value,
    required this.changed,
    required this.arabic,
  });
  final String value;
  final bool arabic;
  final ValueChanged<String> changed;
  @override
  State<_Quantity> createState() => _QuantityState();
}

class _QuantityState extends State<_Quantity> {
  late final controller = TextEditingController(text: widget.value);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void step(int delta) {
    final current =
        double.tryParse(latinDigits(controller.text).replaceAll('٫', '.')) ?? 0;
    final next = delta < 0 && current <= 1 && current > 0
        ? current
        : (current + delta).clamp(.001, 999999999999.999);
    final value = quantityText(next.toStringAsFixed(3));
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    widget.changed(value);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final delta in [-1, 1]) ...[
            if (delta == 1)
              SizedBox(
                width: 48,
                child: TextField(
                  controller: controller,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: widget.changed,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: widget.arabic ? 'الكمية' : 'Qty',
                  ),
                ),
              ),
            IconButton(
              tooltip: delta < 0
                  ? (widget.arabic ? 'تقليل الكمية' : 'Decrease quantity')
                  : (widget.arabic ? 'زيادة الكمية' : 'Increase quantity'),
              constraints: const BoxConstraints(minWidth: 30, minHeight: 40),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              onPressed: () => step(delta),
              icon: Icon(
                delta < 0 ? Icons.chevron_left : Icons.chevron_right,
                size: 18,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
