import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'section_labels.dart';
import 'sections.dart' show sectionPath;

class RequestsList extends StatefulWidget {
  const RequestsList({
    super.key,
    required this.api,
    required this.project,
    required this.arabic,
    required this.open,
    required this.active,
  });
  final TrackApi api;
  final String project;
  final bool arabic, active;
  final ValueChanged<String> open;
  @override
  State<RequestsList> createState() => _RequestsListState();
}

class _RequestsListState extends State<RequestsList> {
  int? status;
  String datePreset = 'all';
  DateTime? fromDate, toDate;
  List<int> statuses = List.generate(statusesEnglish.length, (i) => i);
  final rows = <Map>[];
  String query = '', error = '';
  String? next;
  bool busy = false;
  int generation = 0;
  String t(String ar, String en) => widget.arabic ? ar : en;
  @override
  void initState() {
    super.initState();
    widget.api.changes.addListener(changed);
    load(reset: true);
  }

  void changed() => load(reset: true);
  @override
  void didUpdateWidget(RequestsList old) {
    super.didUpdateWidget(old);
    if (!old.active && widget.active && (rows.isEmpty || next == null))
      load(reset: true);
  }

  @override
  void dispose() {
    widget.api.changes.removeListener(changed);
    super.dispose();
  }

  Future<void> load({bool reset = false, bool force = false}) async {
    if (busy && !reset) return;
    final version = ++generation;
    final path = sectionPath(
      'requests',
      widget.project,
      query: query,
      filters: {
        if (status != null) 'status': status.toString(),
        if (fromDate != null) 'from': _dateOnly(fromDate!),
        if (toDate != null) 'to': _dateOnly(toDate!),
      },
      cursor: reset ? null : next,
    );
    setState(() {
      busy = true;
      error = '';
    });
    void apply(Map<String, dynamic> data) {
      if (!mounted || version != generation) return;
      setState(() {
        if (reset) rows.clear();
        if (data['statuses'] is List)
          statuses = List<int>.from(data['statuses']);
        rows.addAll((data['items'] as List).cast<Map>());
        next = data['next'];
      });
    }

    try {
      apply(
        await widget.api.page(
          path,
          force: force,
          preview: reset ? apply : null,
        ),
      );
    } catch (e) {
      if (mounted && version == generation)
        setState(() {
          if (e is ApiFailure && [401, 403, 404].contains(e.status)) {
            rows.clear();
            next = null;
          }
          error = e.toString();
        });
    } finally {
      if (mounted && version == generation) setState(() => busy = false);
    }
  }

  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  void selectPreset(String preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? from;
    if (preset == 'week') {
      from = today.subtract(const Duration(days: 6));
    } else if (preset == 'month') {
      final month = DateTime(today.year, today.month - 1, 1);
      final lastDay = DateTime(month.year, month.month + 1, 0).day;
      from = DateTime(
        month.year,
        month.month,
        today.day.clamp(1, lastDay).toInt(),
      );
    }
    setState(() {
      datePreset = preset;
      fromDate = from;
      toDate = preset == 'all' ? null : today;
    });
    load(reset: true);
  }

  Future<void> chooseCustomRange() async {
    final now = DateTime.now();
    final initialEnd = toDate ?? DateTime(now.year, now.month, now.day);
    final initialStart =
        fromDate ?? initialEnd.subtract(const Duration(days: 6));
    final range = await showModalBottomSheet<(DateTime, DateTime)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomDateRangeSheet(
        arabic: widget.arabic,
        start: initialStart,
        end: initialEnd,
      ),
    );
    if (range == null || !mounted) return;
    setState(() {
      datePreset = 'custom';
      fromDate = range.$1;
      toDate = range.$2;
    });
    load(reset: true);
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () => load(reset: true, force: true),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
      children: [
        LiveSearch(
          initialQuery: query,
          label: t('بحث في الطلبات', 'Search requests'),
          changed: (v) {
            query = v;
            rows.clear();
            next = null;
            load(reset: true);
          },
        ),
        StatusTabs(
          statuses: statuses,
          value: status,
          arabic: widget.arabic,
          changed: (v) {
            status = v;
            rows.clear();
            next = null;
            load(reset: true);
          },
        ),
        const SizedBox(height: 10),
        RequestDateFilters(
          arabic: widget.arabic,
          selected: datePreset,
          rangeLabel: fromDate != null && toDate != null
              ? '${displayDate(context, _dateOnly(fromDate!))} – ${displayDate(context, _dateOnly(toDate!))}'
              : '',
          onPreset: selectPreset,
          onCustom: chooseCustomRange,
        ),
        const SizedBox(height: 16),
        for (final item in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              tileColor: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: .05),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Text(item['number']),
              subtitle: Text(item['project_name']),
              trailing: SizedBox(
                width: 116,
                child: StatusBadge(
                  item['status'],
                  widget.arabic,
                  compact: true,
                ),
              ),
              onTap: () => widget.open(item['id']),
            ),
          ),
        if (!busy && error.isNotEmpty)
          TextButton(
            onPressed: () => load(reset: rows.isEmpty),
            child: Text(
              t('تعذر التحميل — إعادة المحاولة', 'Could not load — retry'),
            ),
          ),
        if (!busy && rows.isEmpty && error.isEmpty)
          Text(t('لا توجد طلبات', 'No requests')),
        if (!busy && next != null)
          TextButton(
            onPressed: load,
            child: Text(t('عرض المزيد', 'Load more')),
          ),
      ],
    ),
  );
}

class _CustomDateRangeSheet extends StatefulWidget {
  const _CustomDateRangeSheet({
    required this.arabic,
    required this.start,
    required this.end,
  });
  final bool arabic;
  final DateTime start, end;
  @override
  State<_CustomDateRangeSheet> createState() => _CustomDateRangeSheetState();
}

class _CustomDateRangeSheetState extends State<_CustomDateRangeSheet> {
  late DateTime from = widget.start;
  late DateTime to = widget.end;
  String t(String ar, String en) => widget.arabic ? ar : en;

  Future<void> choose(bool isStart) async {
    final picked = await selectWheelDate(
      context,
      initialDate: isStart ? from : to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      arabic: widget.arabic,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        from = DateTime(picked.year, picked.month, picked.day);
        if (from.isAfter(to)) to = from;
      } else {
        to = DateTime(picked.year, picked.month, picked.day);
        if (to.isBefore(from)) from = to;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: Material(
        color: theme.colorScheme.surface,
        child: SizedBox(
          height: 330 + MediaQuery.paddingOf(context).bottom,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t('فترة مخصصة', 'Custom date range'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              _rangeTile(
                context,
                title: t('من', 'From'),
                date: loc.formatMediumDate(from),
                onTap: () => choose(true),
              ),
              _rangeTile(
                context,
                title: t('إلى', 'To'),
                date: loc.formatMediumDate(to),
                onTap: () => choose(false),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: trackBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context, (from, to)),
                    child: Text(t('اختيار الفترة', 'Apply date range')),
                  ),
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rangeTile(
    BuildContext context, {
    required String title,
    required String date,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
    child: Material(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .045),
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        title: Text(title),
        subtitle: Text(date),
        trailing: const Icon(Icons.calendar_month_outlined),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
