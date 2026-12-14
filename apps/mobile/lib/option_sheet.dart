import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';

class OptionSheet extends StatefulWidget {
  const OptionSheet({
    super.key,
    required this.api,
    required this.resource,
    required this.title,
    this.initial = const [],
    this.multi = false,
    this.filters = const {},
    this.selectable = true,
    this.allowOther = false,
    this.maxSelection,
  });
  final TrackApi api;
  final String resource, title;
  final List<Map> initial;
  final bool multi, selectable, allowOther;
  final int? maxSelection;
  final Map<String, String> filters;
  @override
  State<OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends State<OptionSheet> {
  late final selected = <String, Map>{
    for (final row in widget.initial) row['id'].toString(): row,
  };
  final rows = <Map>[];
  String query = '', error = '';
  String otherName = '';
  bool other = false;
  String? cursor;
  bool busy = false;
  int generation = 0;
  bool get ar => widget.api.locale == 'ar';
  String path({bool more = false}) => Uri(
    path: '/api/options',
    queryParameters: {
      'resource': widget.resource,
      if (widget.selectable) 'selectable': '1',
      ...widget.filters,
      if (query.isNotEmpty) 'q': query,
      if (more && cursor != null) 'cursor': cursor!,
    },
  ).toString();
  @override
  void initState() {
    super.initState();
    final cached = widget.api.snapshot(path());
    if (cached != null) {
      rows.addAll((cached['items'] as List).cast<Map>());
      cursor = cached['next'];
    }
    load();
  }

  Future<void> load({bool more = false}) async {
    final version = ++generation;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await widget.api.page(path(more: more));
      if (!mounted || version != generation) return;
      setState(() {
        if (!more) rows.clear();
        rows.addAll((data['items'] as List).cast<Map>());
        cursor = data['next'];
      });
    } catch (e) {
      if (mounted && version == generation)
        setState(() => error = e.toString());
    } finally {
      if (mounted && version == generation) setState(() => busy = false);
    }
  }

  void choose(Map row) {
    final id = row['id'].toString();
    if (widget.multi &&
        !selected.containsKey(id) &&
        widget.maxSelection != null &&
        selected.length >= widget.maxSelection!) {
      TrackToast.error(
        context,
        ar
            ? 'الحد الأقصى ${widget.maxSelection} اختيارًا'
            : 'Select up to ${widget.maxSelection} items',
      );
      return;
    }
    setState(() {
      other = false;
      if (widget.multi && selected.containsKey(id)) {
        selected.remove(id);
      } else {
        if (!widget.multi) selected.clear();
        selected[id] = row;
      }
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const CloseButton(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: LiveSearch(
            initialQuery: query,
            label: ar ? 'بحث' : 'Search',
            typed: (value) {
              query = value;
              generation++;
              setState(() {
                rows.clear();
                cursor = null;
                busy = value.isNotEmpty;
                error = '';
              });
            },
            changed: (v) {
              query = v;
              load();
            },
          ),
        ),
        Flexible(
          child: RadioGroup<String>(
            groupValue: selected.keys.firstOrNull,
            onChanged: (value) {
              if (value == null) return;
              final row = rows
                  .where((item) => item['id'].toString() == value)
                  .firstOrNull;
              if (row != null) choose(row);
            },
            child: ListView(
              shrinkWrap: true,
              children: [
                if (busy && rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SkeletonCards(
                      layout: SkeletonLayout.options,
                      count: 3,
                    ),
                  ),
                if (widget.allowOther) ...[
                  ListTile(
                    leading: Icon(
                      other
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: other
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(ar ? 'آخر' : 'Other'),
                    onTap: () => setState(() {
                      other = true;
                      selected.clear();
                    }),
                  ),
                  if (other)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextField(
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: ar ? 'اسم المورد' : 'Supplier name',
                        ),
                        onChanged: (v) => setState(() => otherName = v),
                      ),
                    ),
                ],
                for (final row in rows)
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      leading: widget.multi
                          ? Checkbox(
                              value: selected.containsKey(row['id']),
                              onChanged: (_) => choose(row),
                            )
                          : Radio<String>(value: row['id'].toString()),
                      title: Text(row['name'].toString()),
                      onTap: () => choose(row),
                    ),
                  ),
                if (error.isNotEmpty)
                  ListTile(
                    title: Text(
                      ar ? 'تعذر تحميل النتائج' : 'Could not load results',
                    ),
                    trailing: TextButton(
                      onPressed: load,
                      child: Text(ar ? 'إعادة المحاولة' : 'Retry'),
                    ),
                  ),
                if (!busy && error.isEmpty && rows.isEmpty && query.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        ar ? 'لا توجد نتائج مطابقة' : 'No matching results',
                      ),
                    ),
                  ),
                if (!busy && cursor != null)
                  TextButton(
                    onPressed: () => load(more: true),
                    child: Text(ar ? 'المزيد' : 'More'),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() {
                    selected.clear();
                    other = false;
                    otherName = '';
                  }),
                  child: Text(ar ? 'إعادة ضبط' : 'Reset'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    other
                        ? [
                            if (otherName.trim().isNotEmpty)
                              {'id': '', 'name': otherName.trim()},
                          ]
                        : selected.values.toList(),
                  ),
                  child: Text(ar ? 'تطبيق' : 'Apply'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
