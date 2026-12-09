import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'section_labels.dart';
import 'sections.dart' show sectionPath;

typedef _DateFilter = ({String preset, DateTime? from, DateTime? to});

DateTime _riyadhToday() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  return DateTime(now.year, now.month, now.day);
}

String _dateOnly(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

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
    if (!old.active && widget.active && (rows.isEmpty || next == null)) {
      load(reset: true);
    }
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
        if (data['statuses'] is List) {
          statuses = List<int>.from(data['statuses']);
        }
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
      if (mounted && version == generation) {
        setState(() {
          if (e is ApiFailure && [401, 403, 404].contains(e.status)) {
            rows.clear();
            next = null;
          }
          error = e.toString();
        });
        TrackToast.error(context, e.toString());
      }
    } finally {
      if (mounted && version == generation) setState(() => busy = false);
    }
  }

  Future<void> chooseDateFilter() async {
    final result = await showModalBottomSheet<_DateFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => _RequestDateFilterSheet(
        arabic: widget.arabic,
        preset: datePreset,
        from: fromDate,
        to: toDate,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      datePreset = result.preset;
      fromDate = result.from;
      toDate = result.to;
    });
    rows.clear();
    next = null;
    load(reset: true, force: true);
  }

  Widget dateFilterButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = datePreset != 'all';
    return Tooltip(
      message: t('فلترة حسب التاريخ', 'Filter by date'),
      child: Material(
        color: trackSurface(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: chooseDateFilter,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant, width: .8),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: selected ? trackBlue : scheme.onSurfaceVariant,
                ),
                if (selected)
                  PositionedDirectional(
                    top: 7,
                    end: 7,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: trackBlue,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: LiveSearch(
                    initialQuery: query,
                    label: t('بحث', 'Search'),
                    changed: (v) {
                      query = v;
                      rows.clear();
                      next = null;
                      load(reset: true);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                dateFilterButton(context),
              ],
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 16),
          ],
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => load(reset: true, force: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              if (busy && rows.isEmpty) const SkeletonCards(),
              for (final item in rows)
                RequestListRow(
                  item: item,
                  arabic: widget.arabic,
                  open: widget.open,
                ),
              if (!busy && error.isNotEmpty)
                TextButton(
                  onPressed: () => load(reset: rows.isEmpty),
                  child: Text(t('إعادة المحاولة', 'Retry')),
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
        ),
      ),
    ],
  );
}

class RequestListRow extends StatelessWidget {
  const RequestListRow({
    super.key,
    required this.item,
    required this.arabic,
    required this.open,
  });
  final Map item;
  final bool arabic;
  final ValueChanged<String> open;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 370;
    final arrow = Directionality.of(context) == TextDirection.rtl
        ? Icons.chevron_left_rounded
        : Icons.chevron_right_rounded;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: trackSurface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: scheme.onSurface.withValues(alpha: .14),
            width: .6,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(item['id']),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        latinDigits(item['number'].toString()),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        (item['created_by_name'] ?? '').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.2,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                SizedBox(
                  width: narrow ? 65 : 76,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      displayDate(context, item['created_at']),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .35,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: StatusBadge(
                      item['status'],
                      arabic,
                      compact: true,
                      uniform: true,
                    ),
                  ),
                ),
                Icon(arrow, size: 19, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestDateFilterSheet extends StatefulWidget {
  const _RequestDateFilterSheet({
    required this.arabic,
    required this.preset,
    required this.from,
    required this.to,
  });
  final bool arabic;
  final String preset;
  final DateTime? from, to;
  @override
  State<_RequestDateFilterSheet> createState() =>
      _RequestDateFilterSheetState();
}

class _RequestDateFilterSheetState extends State<_RequestDateFilterSheet> {
  late String preset = widget.preset;
  late DateTime from =
      widget.from ?? _riyadhToday().subtract(const Duration(days: 6));
  late DateTime to = widget.to ?? _riyadhToday();
  String t(String ar, String en) => widget.arabic ? ar : en;

  static const presets = ['all', 'today', 'week', 'month', 'custom'];
  String label(String value) => switch (value) {
    'all' => t('كل الطلبات', 'Any time'),
    'today' => t('اليوم', 'Today'),
    'week' => t('آخر 7 أيام', 'Last 7 days'),
    'month' => t('آخر 30 يومًا', 'Last 30 days'),
    _ => t('فترة مخصصة', 'Custom range'),
  };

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
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: Material(
        color: trackSurface(context),
        child: SizedBox(
          height: (preset == 'custom' ? 580.0 : 440.0).clamp(
            0.0,
            MediaQuery.sizeOf(context).height * .85,
          ),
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
                padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t(
                          'فلترة الطلبات حسب التاريخ',
                          'Filter requests by date',
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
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
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    for (final option in presets)
                      _radioTile(
                        context,
                        title: label(option),
                        selected: preset == option,
                        onTap: () => setState(() => preset = option),
                      ),
                    if (preset == 'custom') ...[
                      _rangeTile(
                        context,
                        title: t('من', 'From'),
                        date: displayDate(context, _dateOnly(from)),
                        onTap: () => choose(true),
                      ),
                      _rangeTile(
                        context,
                        title: t('إلى', 'To'),
                        date: displayDate(context, _dateOnly(to)),
                        onTap: () => choose(false),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: theme.colorScheme.onSurface
                              .withValues(alpha: .07),
                          foregroundColor: theme.colorScheme.onSurface,
                          side: BorderSide.none,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context, (
                          preset: 'all',
                          from: null,
                          to: null,
                        )),
                        child: Text(t('إعادة ضبط', 'Reset')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: trackBlue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: () {
                          final today = _riyadhToday();
                          final range = switch (preset) {
                            'today' => (from: today, to: today),
                            'week' => (
                              from: today.subtract(const Duration(days: 6)),
                              to: today,
                            ),
                            'month' => (
                              from: today.subtract(const Duration(days: 29)),
                              to: today,
                            ),
                            'custom' => (from: from, to: to),
                            _ => (from: null, to: null),
                          };
                          Navigator.pop(context, (
                            preset: preset,
                            from: range.from,
                            to: range.to,
                          ));
                        },
                        child: Text(t('تطبيق', 'Apply')),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }

  Widget _radioTile(
    BuildContext context, {
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: .07)
            : trackSurface(context),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 1.1 : .7,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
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
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Material(
      color: trackSurface(context),
      borderRadius: BorderRadius.circular(12),
      child: ListTile(
        dense: true,
        title: Text(title),
        subtitle: Text(date),
        trailing: const Icon(Icons.calendar_month_outlined),
        onTap: onTap,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
  );
}
