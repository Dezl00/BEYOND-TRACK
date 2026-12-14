import 'dart:async';
import 'package:flutter/material.dart';
import 'track_widgets.dart';

DateTime riyadhDay([DateTime? at]) {
  final d = (at ?? DateTime.now()).toUtc().add(const Duration(hours: 3));
  return DateTime(d.year, d.month, d.day);
}

DateTimeRange? dateRangeFor(
  String preset,
  DateTimeRange? custom, {
  DateTime? at,
}) {
  if (preset == 'custom') return custom;
  final days = const {'today': 1, 'week': 7, 'month': 30}[preset];
  if (days == null) return null;
  final end = riyadhDay(at);
  return DateTimeRange(
    start: DateTime(end.year, end.month, end.day - days + 1),
    end: end,
  );
}

// Filter network and cached pages identically, using the day shown in the list.
bool inPeriod(Map row, DateTimeRange? range) {
  if (range == null) return true;
  final raw = row['created_at']?.toString() ?? '';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return false;
  final day = raw.length == 10 ? parsed : riyadhDay(parsed);
  return !day.isBefore(range.start) && !day.isAfter(range.end);
}

// Some server versions can return an unfiltered page. Follow newer pages
// until a match, an older page, or the end of the cursor chain.
Future<Map<String, dynamic>> readPeriodPage({
  required String path,
  required DateTimeRange range,
  required Future<Map<String, dynamic>> Function(String) fetch,
  required bool Function() current,
}) async {
  final uri = Uri.parse(path);
  final seen = <String>{
    if (uri.queryParameters['cursor'] != null) uri.queryParameters['cursor']!,
  };
  var target = path;
  while (true) {
    final data = await fetch(target);
    if (!current()) return data;
    final items = (data['items'] as List).cast<Map>();
    final matches = items.where((row) => inPeriod(row, range)).toList();
    final cursor = data['next'] as String?;
    if (cursor == null || !seen.add(cursor))
      return {...data, 'items': matches, 'next': null};
    if (matches.isNotEmpty || items.isEmpty || seen.length >= 8)
      return {...data, 'items': matches};
    final first = DateTime.tryParse(
      items.first['created_at']?.toString() ?? '',
    );
    if (first != null && riyadhDay(first).isBefore(range.start)) {
      return {...data, 'items': matches, 'next': null};
    }
    target = uri
        .replace(queryParameters: {...uri.queryParameters, 'cursor': cursor})
        .toString();
  }
}

mixin PeriodRefresh<T extends StatefulWidget> on State<T> {
  String get period;
  void reloadPeriod();
  late DateTime _day;
  Timer? _timer;
  late final AppLifecycleListener _listener;
  @override
  void initState() {
    super.initState();
    _day = riyadhDay();
    _listener = AppLifecycleListener(onResume: _check);
    _check();
  }

  void _check() {
    final now = DateTime.now().toUtc();
    final today = riyadhDay(now);
    final changed = today != _day;
    _day = today;
    _timer?.cancel();
    _timer = Timer(
      DateTime.utc(today.year, today.month, today.day, 21).difference(now) +
          const Duration(seconds: 1),
      _check,
    );
    if (changed && dateRangeFor(period, null) != null) reloadPeriod();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _listener.dispose();
    super.dispose();
  }
}

class PeriodButton extends StatelessWidget {
  const PeriodButton({
    super.key,
    required this.arabic,
    required this.preset,
    required this.dates,
    required this.onPressed,
  });
  final bool arabic;
  final String preset;
  final DateTimeRange? dates;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    String day(DateTime d) =>
        displayDate(context, d.toIso8601String().split('T').first);
    final label = switch (preset) {
      'today' => arabic ? 'اليوم' : 'Today',
      'week' => arabic ? '7 أيام' : '7 days',
      'month' => arabic ? '30 يومًا' : '30 days',
      'custom' when dates != null =>
        day(dates!.start) + ' – ' + day(dates!.end),
      _ => arabic ? 'التاريخ' : 'Date',
    };
    final selected = preset != 'all';
    return Tooltip(
      message: arabic ? 'فلترة حسب التاريخ' : 'Filter by date',
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surfaceContainerLow,
          foregroundColor: palette.onSurface,
          minimumSize: const Size(44, filterHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          side: BorderSide(
            color: selected ? palette.primary : palette.outlineVariant,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: onPressed,
        icon: Icon(
          selected ? Icons.event_available : Icons.calendar_today_outlined,
          size: 16,
        ),
        label: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}

class SearchAndDate extends StatelessWidget {
  const SearchAndDate({
    super.key,
    required this.search,
    required this.button,
    required this.custom,
  });
  final Widget search, button;
  final bool custom;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      if (custom ||
          box.maxWidth < 300 ||
          MediaQuery.textScalerOf(ctx).scale(12) > 15) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            search,
            const SizedBox(height: filterGap),
            button,
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: search),
          const SizedBox(width: 8),
          button,
        ],
      );
    },
  );
}

class TrackDateSheet extends StatefulWidget {
  const TrackDateSheet({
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
  State<TrackDateSheet> createState() => TrackDateSheetState();
}

class TrackDateSheetState extends State<TrackDateSheet> {
  late String preset = widget.preset;
  DateTime get today => riyadhDay();
  late DateTime from =
      widget.dates?.start ?? today.subtract(const Duration(days: 6));
  late DateTime to = widget.dates?.end ?? today;
  String t(String ar, String en) => widget.arabic ? ar : en;
  ({String preset, DateTimeRange? dates}) result(String value) {
    return (
      preset: value,
      dates: dateRangeFor(
        value,
        value == 'custom' ? DateTimeRange(start: from, end: to) : null,
      ),
    );
  }

  String selectedPeriodLabel(BuildContext context) {
    final range = dateRangeFor(preset, null)!;
    String format(DateTime d) =>
        displayDate(context, d.toIso8601String().split('T').first);
    return range.start == range.end
        ? format(range.start)
        : format(range.start) + ' – ' + format(range.end);
  }

  Future<void> choose(bool start) async {
    final date = await selectWheelDate(
      context,
      initialDate: start ? from : to,
      firstDate: start ? DateTime(2000) : from,
      lastDate: start ? to : DateTime(2200, 12, 31),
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
      ('week', t('آخر 7 أيام', 'Last 7 days')),
      ('month', t('آخر 30 يومًا', 'Last 30 days')),
      ('custom', t('فترة مخصصة', 'Custom range')),
    ];
    return Material(
      color: trackSurface(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      16,
                      12,
                      8,
                    ),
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
                  for (final option in options)
                    ListTile(
                      leading: Icon(
                        preset == option.$1
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                      ),
                      title: Text(option.$2),
                      subtitle:
                          preset == option.$1 &&
                              preset != 'all' &&
                              preset != 'custom'
                          ? Text(selectedPeriodLabel(context))
                          : null,
                      selected: preset == option.$1,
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
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(44, 48),
                      ),
                      onPressed: () => Navigator.pop(context, result('all')),
                      child: Text(t('إعادة ضبط', 'Reset')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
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
