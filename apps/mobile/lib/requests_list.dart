import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'section_labels.dart';
import 'sections.dart' show sectionPath;

import 'date_filters.dart';
import 'status_menu.dart';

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
    this.sources = const ['requests'],
  });
  final TrackApi api;
  final List<String> sources;
  final String project;
  final bool arabic, active;
  final ValueChanged<String> open;
  @override
  State<RequestsList> createState() => _RequestsListState();
}

class _RequestsListState extends State<RequestsList>
    with PeriodRefresh<RequestsList> {
  @override
  String get period => datePreset;
  @override
  void reloadPeriod() => load(reset: true, force: true);
  bool retryReset = true;
  int? status;
  String datePreset = 'all';
  DateTimeRange? custom;
  DateTimeRange? get dates => dateRangeFor(period, custom);
  late String source = widget.sources.first;
  List<int> get sourceStatuses =>
      departmentStatuses[source] ??
      List.generate(statusesEnglish.length, (i) => i);
  late List<int> statuses = sourceStatuses;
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
    if (old.arabic != widget.arabic ||
        (!old.active && widget.active && (rows.isEmpty || next == null))) {
      load(reset: true);
    }
  }

  @override
  void dispose() {
    widget.api.changes.removeListener(changed);
    super.dispose();
  }

  Future<void> load({bool reset = false, bool force = false}) async {
    if (!reset && (busy || next == null)) return;
    retryReset = reset;
    final range = dates;
    final fromDate = range?.start, toDate = range?.end;
    final version = ++generation;
    final path = sectionPath(
      source,
      widget.project,
      query: query,
      filters: {
        if (status != null) 'status': status.toString(),
        if (fromDate != null) 'from': _dateOnly(fromDate),
        if (toDate != null) 'to': _dateOnly(toDate),
      },
      cursor: reset ? null : next,
    );
    setState(() {
      busy = true;
      error = '';
      if (reset) {
        rows.clear();
        next = null;
      }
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
        range == null
            ? await widget.api.page(
                path,
                force: force,
                preview: reset ? apply : null,
              )
            : await readPeriodPage(
                path: path,
                range: range,
                fetch: (url) => widget.api.page(url, force: force),
                current: () => mounted && generation == version,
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

  void selectStatus(int? id) {
    status = id;
    load(reset: true);
  }

  Future<void> chooseStatus() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final range = dates;
    final path = sectionPath(
      source,
      widget.project,
      query: query,
      filters: {
        'counts': '1',
        if (range != null) 'from': _dateOnly(range.start),
        if (range != null) 'to': _dateOnly(range.end),
      },
    );
    final id = await showTrackSheet<int>(
      context,
      StatusMenu(
        api: widget.api,
        path: path,
        range: range,
        statuses: statuses,
        selected: status,
        arabic: widget.arabic,
      ),
      height: .8,
      screenFraction: true,
    );
    if (mounted && id != null) selectStatus(id);
  }

  Future<void> chooseDateFilter() async {
    final result =
        await showTrackSheet<({String preset, DateTimeRange? dates})>(
          context,
          TrackDateSheet(
            arabic: widget.arabic,
            preset: period,
            dates: dates,
            title: t('فلترة الطلبات حسب التاريخ', 'Filter requests by date'),
            allLabel: t('كل الطلبات', 'Any time'),
          ),
          height: MediaQuery.textScalerOf(context).scale(14) > 18 ? 0.9 : 0.70,
        );
    if (!mounted || result == null) return;
    setState(() {
      datePreset = result.preset;
      custom = period == 'custom' ? result.dates : null;
    });
    await load(reset: true, force: true);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            if (widget.sources.length > 1) ...[
              DropdownButton<String>(
                value: source,
                isExpanded: true,
                items: [
                  for (final id in widget.sources)
                    DropdownMenuItem(
                      value: id,
                      child: Text(
                        (widget.arabic ? sectionArabic : sectionEnglish)[id] ??
                            id,
                      ),
                    ),
                ],
                onChanged: (id) {
                  if (id == null || id == source) return;
                  source = id;
                  status = null;
                  statuses = sourceStatuses;
                  load(reset: true);
                },
              ),
              const SizedBox(height: filterGap),
            ],
            SearchAndDate(
              custom: period == 'custom',
              search: LiveSearch(
                initialQuery: query,
                label: t('بحث', 'Search'),
                typed: (v) {
                  generation++;
                  setState(() {
                    query = v;
                    rows.clear();
                    next = null;
                    busy = true;
                    error = '';
                  });
                },
                changed: (v) {
                  query = v;
                  load(reset: true);
                },
              ),
              button: PeriodButton(
                arabic: widget.arabic,
                preset: period,
                dates: dates,
                onPressed: chooseDateFilter,
              ),
            ),
            const SizedBox(height: filterGap),
            Row(
              children: [
                IconButton(
                  tooltip: t('حالات الطلب', 'Request statuses'),
                  onPressed: chooseStatus,
                  icon: const StatusMenuIcon(),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: StatusTabs(
                    statuses: statuses,
                    value: status,
                    arabic: widget.arabic,
                    changed: selectStatus,
                  ),
                ),
              ],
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
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.viewPaddingOf(context).bottom + 86,
            ),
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
                  onPressed: () => load(reset: retryReset, force: true),
                  child: Text(t('إعادة المحاولة', 'Retry')),
                ),
              if (!busy && rows.isEmpty && error.isEmpty && next == null)
                Text(t('لا توجد طلبات', 'No requests')),
              if (!busy && error.isEmpty && next != null)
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
    const arrow = Icons.chevron_right_rounded;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: trackSurface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: scheme.surfaceContainerLow, width: .6),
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
