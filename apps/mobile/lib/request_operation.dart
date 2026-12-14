import 'option_sheet.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'track_header.dart';
import 'track_widgets.dart';

class RequestOperation extends StatefulWidget {
  const RequestOperation({
    super.key,
    required this.api,
    required this.request,
    required this.action,
    required this.title,
  });
  final TrackApi api;
  final Map request;
  final String action, title;
  @override
  State<RequestOperation> createState() => _RequestOperationState();
}

class _RequestOperationState extends State<RequestOperation> {
  final key = TrackApi.operationId();
  final evidence = <Map<String, String>>[],
      alternatives = <Map<String, String>>[];
  final amounts = <String, Map<String, String>>{},
      decisions = <String, bool>{},
      comments = <String, String>{};
  late String notes = widget.action == 'edit'
      ? widget.request['notes'] ?? ''
      : '';
  String date = '', supplier = '', supplierName = '';
  @override
  void initState() {
    super.initState();
    if (action == 'quotations') {
      widget.api
          .prepare('/api/options?resource=suppliers&selectable=1')
          .catchError((_) {});
    }
  }

  Future<void> chooseSupplier() async {
    final selected = await showTrackSheet<List<Map>>(
      context,
      OptionSheet(
        api: widget.api,
        resource: 'suppliers',
        title: t('المورد', 'Supplier'),
        allowOther: true,
        initial: [
          if (supplier.isNotEmpty) {'id': supplier, 'name': supplierName},
        ],
      ),
    );
    if (selected == null || !mounted) return;
    if (selected.isEmpty) {
      setState(() {
        supplier = '';
        supplierName = '';
      });
      return;
    }
    final row = selected.first;
    setState(() => busy = true);
    try {
      var id = row['id'].toString();
      if (id.isEmpty) {
        final result = await widget.api.call('/api/commands', {
          'command': 'supplier',
          'data': {'name': row['name']},
        });
        id = result['id'];
      }
      if (mounted)
        setState(() {
          supplier = id;
          supplierName = row['name'];
        });
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseDelivery() async {
    final d = await selectWheelDate(
      context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: DateTime.tryParse(date) ?? DateTime.now(),
      arabic: widget.api.locale == 'ar',
    );
    if (d != null && mounted)
      setState(() => date = d.toIso8601String().split('T').first);
  }

  bool busy = false;
  String get action => widget.action;
  List get lines => widget.request['lines'];
  String t(String a, String b) => widget.api.locale == 'ar' ? a : b;
  late Future<Map<String, dynamic>> suppliers = loadSuppliers();
  Future<Map<String, dynamic>> loadSuppliers() async {
    try {
      return await widget.api.page(
        '/api/options?resource=suppliers&selectable=1',
      );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
      rethrow;
    }
  }

  Future<void> attach(String purpose, List<Map<String, String>> files) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.api.pickAttachments(
        widget.request['id'],
        purpose,
        key,
        onUploaded: (file) {
          if (mounted) setState(() => files.add(file));
        },
      );
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy) return;
    const attachmentActions = {'quotations', 'payment', 'invoice', 'receive'};
    if (attachmentActions.contains(action) && evidence.isEmpty) {
      TrackToast.error(
        context,
        t(
          'أرفق المستند المطلوب قبل الإرسال',
          'Attach the required document before sending',
        ),
      );
      return;
    }
    if (action == 'quotations' &&
        (supplier.isEmpty ||
            date.isEmpty ||
            lines.any((l) {
              final raw = latinDigits(
                amounts[l['id']]?['price'] ?? '',
              ).replaceAll('٫', '.');
              final price = double.tryParse(raw);
              return price == null ||
                  !price.isFinite ||
                  price < 0 ||
                  !RegExp(r'^\d{1,12}(\.\d{1,2})?$').hasMatch(raw);
            }))) {
      TrackToast.error(
        context,
        t(
          'حدد المورد والتاريخ وأدخل أسعار المواد',
          'Choose a supplier, date and valid prices',
        ),
      );
      return;
    }
    final req = widget.request;
    final data = <String, dynamic>{'id': req['id'], 'version': req['version']};
    final ids = evidence.map((e) => e['id']).toList();
    var cmd = action;
    switch (action) {
      case 'technicalReview':
        cmd = 'technical-review';
        data['lines'] = [
          for (final l in lines)
            {
              'id': l['id'],
              'approved': decisions[l['id']],
              'note': comments[l['id']] ?? '',
            },
        ];
      case 'quotations':
        data.addAll({
          'selectedIndex': 0,
          'offers': [
            {
              'supplierId': supplier,
              'expectedAt': date,
              'prices': [
                for (final l in lines)
                  {
                    'id': l['id'],
                    'price': latinDigits(
                      amounts[l['id']]?['price'] ?? '',
                    ).replaceAll('٫', '.'),
                  },
              ],
            },
          ],
          'uploadKey': key,
          'attachmentIds': ids,
          'alternativeAttachmentIds': alternatives.map((e) => e['id']).toList(),
        });
      case 'payment':
      case 'invoice':
        cmd = action == 'payment' ? 'order' : 'invoice';
        data.addAll({'key': key, 'attachmentIds': ids});
      case 'receive':
        cmd = 'receipt';
        data.clear();
        data.addAll({
          'requestId': req['id'],
          'key': key,
          'attachmentIds': ids,
          'notes': notes,
          'lines': [
            for (final l in lines)
              {
                'lineId': l['id'],
                for (final k in [
                  'accepted',
                  'damaged',
                  'rejected',
                  'returned',
                  'notReceived',
                ])
                  k: amounts[l['id']]?[k] ?? '0',
              },
          ],
        });
      case 'edit':
        cmd = 'request';
        data.addAll({
          'projectId': req['project_id'],
          'notes': notes,
          'requiredBy': req['required_by']?.toString().split('T').first ?? '',
          'lines': [
            for (final l in lines)
              {
                'materialId': l['material_id'],
                'quantity':
                    amounts[l['id']]?['quantity'] ?? l['quantity'].toString(),
                'notes': l['notes'] ?? '',
              },
          ],
        });
      case 'overage':
        data.remove('version');
    }
    if (action == 'technicalReview' &&
        lines.any(
          (l) =>
              decisions[l['id']] == null ||
              (decisions[l['id']] == false &&
                  (comments[l['id']] ?? '').trim().isEmpty),
        )) {
      TrackToast.error(
        context,
        t(
          'راجع كل مادة وأدخل سبب الرفض',
          'Review every item and enter a reason for each rejection',
        ),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final sent = await widget.api.sendOrQueue({'command': cmd, 'data': data});
      if (mounted) {
        TrackToast.success(
          context,
          sent
              ? t('تم تنفيذ الإجراء بنجاح', 'Action completed successfully')
              : t('بانتظار المزامنة', 'Pending sync'),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        TrackToast.error(context, e.toString());
      }
    }
  }

  Widget evidencePicker(
    String purpose,
    List<Map<String, String>> files,
    String label,
  ) => Column(
    children: [
      for (final f in files)
        ListTile(
          title: Text(f['name']!),
          trailing: IconButton(
            icon: const Icon(Icons.close),
            onPressed: busy ? null : () => setState(() => files.remove(f)),
          ),
        ),
      OutlinedButton.icon(
        style: purpose == 'alternative'
            ? OutlinedButton.styleFrom(
                shape: const StadiumBorder(),
                backgroundColor: trackBlue.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? .24
                      : .10,
                ),
                foregroundColor: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xffc2d9ff)
                    : trackBlue,
                side: BorderSide.none,
              )
            : null,
        icon: const Icon(Icons.attach_file),
        onPressed: busy ? null : () => attach(purpose, files),
        label: Text(label),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => action == 'quotations'
      ? quotationPage()
      : Scaffold(
          appBar: TrackHeader(
            api: widget.api,
            title: widget.title,
            selectable: false,
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SlideToSend(
                busy: busy,
                onSubmit: save,
                label: switch (action) {
                  'technicalReview' => t(
                    'اسحب لإرسال المراجعة',
                    'Slide to send review',
                  ),
                  'receive' => t(
                    'اسحب لتأكيد الاستلام',
                    'Slide to confirm receipt',
                  ),
                  'payment' => t(
                    'اسحب لتأكيد الدفع',
                    'Slide to confirm payment',
                  ),
                  'invoice' => t(
                    'اسحب لإرسال الفاتورة',
                    'Slide to send invoice',
                  ),
                  'overage' => t(
                    'اسحب لاعتماد التجاوز',
                    'Slide to approve overage',
                  ),
                  'edit' => t('اسحب لحفظ التعديلات', 'Slide to save changes'),
                  _ => t('اسحب للتأكيد', 'Slide to confirm'),
                },
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                latinDigits(widget.request['number'].toString()),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (action == 'quotations') ...[
                FutureBuilder(
                  future: suppliers,
                  builder: (_, s) {
                    if (s.hasError)
                      return TextButton(
                        onPressed: () =>
                            setState(() => suppliers = loadSuppliers()),
                        child: Text(
                          t('إعادة تحميل الموردين', 'Retry suppliers'),
                        ),
                      );
                    return DropdownButtonFormField<String>(
                      decoration: InputDecoration(
                        labelText: t('المورد', 'Supplier'),
                      ),
                      items: [
                        for (final v in s.data?['items'] ?? [])
                          DropdownMenuItem(
                            value: v['id'] as String,
                            child: Text(v['name']),
                          ),
                      ],
                      onChanged: (id) => supplier = id ?? '',
                    );
                  },
                ),
                ListTile(
                  title: Text(t('تاريخ التوريد', 'Expected delivery')),
                  subtitle: Text(date),
                  onTap: () async {
                    final d = await selectWheelDate(
                      context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                      arabic: widget.api.locale == 'ar',
                    );
                    if (d != null && mounted)
                      setState(
                        () => date = d.toIso8601String().split('T').first,
                      );
                  },
                ),
              ],
              if (['receive', 'edit'].contains(action))
                TextFormField(
                  initialValue: notes,
                  onChanged: (v) => notes = v,
                  decoration: InputDecoration(labelText: t('ملاحظات', 'Notes')),
                ),
              if ([
                'quotations',
                'receive',
                'edit',
                'technicalReview',
                'overage',
              ].contains(action))
                for (final l in lines) ...[
                  if (action != 'technicalReview')
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(latinDigits(l['material_name'].toString())),
                      subtitle: Text(
                        '${quantityText(l['quantity'])} ${l['unit_name'] ?? ''}',
                      ),
                    ),
                  if (action == 'technicalReview') ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            latinDigits(l['material_name'].toString()),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          quantityText(l['quantity']),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 6),
                        for (final choice in [true, false]) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () =>
                                setState(() => decisions[l['id']] = choice),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: decisions[l['id']] == choice
                                    ? (choice
                                          ? (Theme.of(context).brightness ==
                                                    Brightness.dark
                                                ? const Color(0xff183a26)
                                                : const Color(0xffd9f5df))
                                          : Theme.of(
                                              context,
                                            ).colorScheme.errorContainer)
                                    : Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                choice
                                    ? t('اعتماد', 'Approve')
                                    : t('رفض', 'Reject'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: decisions[l['id']] == choice
                                      ? (choice
                                            ? (Theme.of(context).brightness ==
                                                      Brightness.dark
                                                  ? const Color(0xff91e2a6)
                                                  : const Color(0xff126746))
                                            : Theme.of(
                                                context,
                                              ).colorScheme.onErrorContainer)
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                          if (choice) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      latinDigits((l['notes'] ?? '').toString()),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (v) => comments[l['id']] = v,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        labelText: decisions[l['id']] == false
                            ? t('سبب الرفض', 'Rejection reason')
                            : t('ملاحظة', 'Note'),
                      ),
                    ),
                  ] else
                    for (final e
                        in (action == 'receive'
                                ? {
                                    'accepted': t('مقبول', 'Accepted'),
                                    'damaged': t('تالف', 'Damaged'),
                                    'rejected': t('مرفوض', 'Rejected'),
                                    'returned': t('مرتجع', 'Returned'),
                                    'notReceived': t(
                                      'لم يستلم',
                                      'Not received',
                                    ),
                                  }
                                : action == 'edit'
                                ? {'quantity': t('الكمية', 'Quantity')}
                                : action == 'quotations'
                                ? {'price': t('السعر', 'Price')}
                                : <String, String>{})
                            .entries)
                      TextFormField(
                        initialValue: action == 'edit'
                            ? quantityText(l['quantity'])
                            : null,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(labelText: e.value),
                        onChanged: (v) => (amounts[l['id']] ??= {})[e.key] = v,
                      ),
                ],
              if ([
                'quotations',
                'payment',
                'invoice',
                'receive',
              ].contains(action))
                evidencePicker(
                  {'quotations': 'quotation', 'receive': 'receipt'}[action] ??
                      action,
                  evidence,
                  t('إرفاق المستند', 'Attach evidence'),
                ),
              if (action == 'quotations')
                evidencePicker(
                  'alternative',
                  alternatives,
                  t('عروض بديلة', 'Alternative offers'),
                ),
              const SizedBox(height: 16),
            ],
          ),
        );
  Widget quotationPage() => Scaffold(
    appBar: TrackHeader(
      api: widget.api,
      title: widget.title,
      selectable: false,
      trailing: Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: Text(
          latinDigits(widget.request['number'].toString()),
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SlideToSend(
          label: t('اسحب لإرسال عرض السعر', 'Slide to send quotation'),
          busy: busy,
          onSubmit: save,
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerLow,
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  side: BorderSide.none,
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: busy ? null : chooseSupplier,
                child: Row(
                  children: [
                    const Icon(Icons.storefront_outlined, size: 18),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        supplierName.isEmpty
                            ? t('المورد', 'Supplier')
                            : supplierName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerLow,
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  side: BorderSide.none,
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: busy ? null : chooseDelivery,
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_outlined, size: 18),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        date.isEmpty
                            ? t('تاريخ التوريد', 'Delivery date')
                            : displayDate(context, date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(flex: 4, child: Text(t('المادة', 'Material'))),
            Expanded(child: Text(t('الكمية', 'Qty'))),
            Expanded(child: Text(t('الوحدة', 'Unit'))),
            SizedBox(width: 88, child: Text(t('السعر', 'Price'))),
          ],
        ),
        const Divider(),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    line['material_name'].toString(),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    quantityText(line['quantity']),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    line['unit_name'] ?? '',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                SizedBox(
                  width: 88,
                  child: TextFormField(
                    key: ValueKey(line['id']),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      hintText: '0',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                    ),
                    onChanged: (v) =>
                        (amounts[line['id']] ??= {})['price'] = latinDigits(v),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        for (final file in evidence)
          ListTile(
            title: Text(file['name']!),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              onPressed: busy
                  ? null
                  : () => setState(() => evidence.remove(file)),
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff183a26)
                  : const Color(0xffd9f5df)),
              foregroundColor: (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff91e2a6)
                  : const Color(0xff126746)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: busy ? null : () => attach('quotation', evidence),
            child: Text(t('إرفاق عرض السعر', 'Attach quotation')),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          constraints: const BoxConstraints(minHeight: 150),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              if (alternatives.isEmpty)
                SizedBox(
                  height: 120,
                  child: Center(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 12,
                        ),
                        backgroundColor: trackBlue.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? .24
                              : .10,
                        ),
                        foregroundColor:
                            Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xffc2d9ff)
                            : trackBlue,
                      ),
                      onPressed: busy
                          ? null
                          : () => attach('alternative', alternatives),
                      child: Text(t('عروض بديلة', 'Alternative offers')),
                    ),
                  ),
                ),
              for (final file in alternatives)
                ListTile(
                  title: Text(file['name']!),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: busy
                        ? null
                        : () => setState(() => alternatives.remove(file)),
                  ),
                ),
              if (alternatives.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: trackBlue.withValues(
                        alpha: Theme.of(context).brightness == Brightness.dark
                            ? .24
                            : .10,
                      ),
                      foregroundColor:
                          Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xffc2d9ff)
                          : trackBlue,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: busy
                        ? null
                        : () => attach('alternative', alternatives),
                    child: Text(t('إضافة المزيد', 'Add more')),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
