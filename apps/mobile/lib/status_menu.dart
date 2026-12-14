import 'package:flutter/material.dart';
import 'api.dart';
import 'date_filters.dart';
import 'section_labels.dart';

class StatusMenuIcon extends StatelessWidget {
  const StatusMenuIcon({super.key});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final width in [23.0, 16.0, 23.0])
        Container(
          width: width,
          height: 2.3,
          margin: const EdgeInsets.symmetric(vertical: 2.1),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
    ],
  );
}

class StatusMenu extends StatefulWidget {
  const StatusMenu({
    super.key,
    required this.api,
    required this.path,
    required this.range,
    required this.statuses,
    required this.selected,
    required this.arabic,
  });
  final TrackApi api;
  final String path;
  final DateTimeRange? range;
  final List<int> statuses;
  final int? selected;
  final bool arabic;
  @override
  State<StatusMenu> createState() => _StatusMenuState();
}

class _StatusMenuState extends State<StatusMenu> {
  late Future<Map<int, int>> totals = readTotals();
  Future<Map<int, int>> readTotals() async {
    final uri = Uri.parse(widget.path);
    final result = <int, int>{};
    final cursors = <String>{};
    var path = widget.path;
    while (mounted) {
      final data = await widget.api.page(path, force: true);
      final counts = data['counts'];
      if (counts is Map) {
        return {
          for (final entry in counts.entries)
            int.parse(entry.key.toString()): entry.value as int,
        };
      }
      // Older deployments return normal pages. Count every page in the same scope.
      for (final row in (data['items'] as List).cast<Map>()) {
        if (!inPeriod(row, widget.range)) continue;
        final id = row['status'] as int;
        result[id] = (result[id] ?? 0) + 1;
      }
      final cursor = data['next'] as String?;
      if (cursor == null) break;
      if (!cursors.add(cursor)) throw StateError('Repeated request cursor');
      path = uri
          .replace(queryParameters: {...uri.queryParameters, 'cursor': cursor})
          .toString();
    }
    return result;
  }

  String countLabel(int n) {
    if (!widget.arabic) return n == 1 ? '1 request' : '$n requests';
    return n % 100 >= 3 && n % 100 <= 10 ? '$n طلبات' : '$n طلب';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final labels = widget.arabic ? statusesArabic : statusesEnglish;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.arabic ? 'حالات الطلب' : 'Request statuses',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<int, int>>(
            future: totals,
            builder: (context, snapshot) {
              return Column(
                children: [
                  if (snapshot.hasError)
                    TextButton.icon(
                      onPressed: () => setState(() => totals = readTotals()),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        widget.arabic
                            ? 'تعذّر تحميل الأعداد، أعد المحاولة'
                            : 'Could not load counts. Retry',
                      ),
                    ),
                  Expanded(
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: widget.statuses.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: .6,
                        indent: 20,
                        endIndent: 20,
                        color: colors.outlineVariant,
                      ),
                      itemBuilder: (context, index) {
                        final id = widget.statuses[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          selected: id == widget.selected,
                          title: Text(labels[id]),
                          trailing: Text(
                            snapshot.hasData
                                ? countLabel(snapshot.data![id] ?? 0)
                                : snapshot.hasError
                                ? '—'
                                : '…',
                            style: theme.textTheme.labelLarge,
                          ),
                          onTap: () => Navigator.pop(context, id),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
