import 'package:flutter/material.dart';
import 'api.dart';
import 'track_widgets.dart';
import 'section_labels.dart';

Future<bool> prepareNavigation(
  BuildContext context,
  TrackApi api,
  List<String> paths,
) async {
  final session = api.session;
  try {
    await Future.wait(paths.map(api.prepare));
    return context.mounted &&
        session == api.session &&
        ModalRoute.of(context)?.isCurrent != false;
  } catch (error) {
    if (context.mounted && session == api.session) {
      TrackToast.error(context, error.toString());
    }
    return false;
  }
}

Future<void> chooseProject(
  BuildContext context,
  TrackApi api, {
  bool anchored = false,
}) async {
  final picker = _ProjectPicker(api: api, arabic: api.locale == 'ar');
  final selected = await showModalBottomSheet<({String id, String name})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .32),
    builder: (_) => _ProjectPickerSheet(child: picker),
  );
  if (selected != null && context.mounted) api.project.value = selected;
}

class _ProjectPickerSheet extends StatelessWidget {
  const _ProjectPickerSheet({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    child: Material(
      color: trackSurface(context),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: .25),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class _ProjectPicker extends StatefulWidget {
  const _ProjectPicker({required this.api, required this.arabic});
  final TrackApi api;
  final bool arabic;
  @override
  State<_ProjectPicker> createState() => _ProjectPickerState();
}

class _ProjectPickerState extends State<_ProjectPicker> {
  final items = <Map>[];
  String? cursor, issue;
  bool busy = false;
  late String selectedId, selectedName;
  @override
  void initState() {
    super.initState();
    selectedId = widget.api.project.value.id;
    selectedName = widget.api.project.value.name;
    load();
  }

  Future<void> load() async {
    if (busy) return;
    if (mounted)
      setState(() {
        busy = true;
        issue = null;
      });
    try {
      final response = await widget.api.page(
        Uri(
          path: '/api/options',
          queryParameters: {
            'resource': 'projects',
            if (cursor != null) 'cursor': cursor!,
          },
        ).toString(),
      );
      if (mounted)
        setState(() {
          items.addAll((response['items'] as List).cast<Map>());
          cursor = response['next'];
        });
    } catch (e) {
      if (mounted) {
        setState(() => issue = e.toString());
        TrackToast.error(context, e.toString());
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = search.text.trim().toLowerCase();
    final filtered = items
        .where((row) => row['name'].toString().toLowerCase().contains(query))
        .toList();

    Widget tile(String name, String id) {
      final selected = id == selectedId;
      return Material(
        color: selected
            ? scheme.primary.withValues(alpha: .07)
            : trackSurface(context),
        child: InkWell(
          onTap: () => setState(() {
            selectedId = id;
            selectedName = id.isEmpty ? '' : name;
          }),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 3, 16, 3),
            child: Row(
              children: [
                Radio<String>(
                  value: id,
                  groupValue: selectedId,
                  activeColor: trackBlue,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      selectedId = value;
                      selectedName = value.isEmpty ? '' : name;
                    });
                  },
                ),
                Expanded(
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: widget.arabic ? 'بحث عن مشروع' : 'Search projects',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: trackSurface(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: scheme.outlineVariant, width: .8),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: scheme.outlineVariant, width: .8),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: scheme.primary.withValues(alpha: .65)),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              tile(widget.arabic ? 'كل المشاريع' : 'All projects', ''),
              for (final row in filtered)
                tile(row['name'].toString(), row['id'].toString()),
              if (busy)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator.adaptive()),
                ),
              if (issue != null)
                ListTile(
                  title: Text(widget.arabic ? 'تعذر تحميل المشاريع' : 'Could not load projects'),
                  subtitle: Text(widget.arabic ? 'إعادة المحاولة' : 'Retry'),
                  onTap: load,
                ),
              if (!busy && issue == null && cursor != null)
                Center(
                  child: TextButton(
                    onPressed: load,
                    child: Text(widget.arabic ? 'المزيد' : 'Load more'),
                  ),
                ),
              if (!busy && filtered.isEmpty && query.isNotEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      widget.arabic
                          ? 'لا توجد مشاريع مطابقة'
                          : 'No matching projects',
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: scheme.onSurface.withValues(alpha: .07),
                    foregroundColor: scheme.onSurface,
                    side: BorderSide.none,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  onPressed: () => setState(() {
                    selectedId = '';
                    selectedName = '';
                  }),
                  child: Text(widget.arabic ? 'إعادة ضبط' : 'Reset'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: trackBlue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  onPressed: () => Navigator.pop(
                    context,
                    (id: selectedId, name: selectedName),
                  ),
                  child: Text(widget.arabic ? 'تطبيق' : 'Apply'),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: MediaQuery.paddingOf(context).bottom),
      ],
    );
  }
}

class TrackHeader extends StatelessWidget implements PreferredSizeWidget {
  const TrackHeader({
    super.key,
    required this.api,
    required this.title,
    this.home = false,
    this.account,
    this.notifications,
    this.onRequest,
    this.back,
    this.afterChange,
    this.titleContent,
    this.homeSummary,
    this.primary = false,
    this.selectable = true,
  });
  final TrackApi api;
  final ValueChanged<String>? onRequest;
  final String title;
  final Widget? titleContent;
  final bool home, primary, selectable;
  final Widget? homeSummary;
  final VoidCallback? back, afterChange, account, notifications;
  @override
  Size get preferredSize =>
      Size.fromHeight(72 + (homeSummary == null ? 0 : 252));
  @override
  Widget build(BuildContext context) {
    Widget notificationButton() => notifications == null
        ? const SizedBox(width: 40)
        : Builder(
            builder: (anchor) => IconButton(
              tooltip: api.locale == 'ar' ? 'الإشعارات' : 'Notifications',
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                final result = await anchoredPanel<String>(
                  anchor,
                  _NotificationMenu(api: api),
                  width: 312,
                );
                if (!anchor.mounted || result == null) return;
                if (result == 'all') {
                  notifications?.call();
                } else {
                  onRequest?.call(result);
                }
              },
              icon: const Icon(Icons.notifications_none_rounded, size: 23),
            ),
          );

    Widget profileButton() => InkWell(
      onTap: account,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Directionality(
          textDirection: api.locale == 'ar'
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: Colors.white.withValues(alpha: .18),
                child: const Icon(Icons.person_rounded, size: 21),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  title.trim().split(RegExp(r'\s+')).first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget projectControl() => Expanded(
      child: Center(
        child: selectable ? projectPicker() : const SizedBox.shrink(),
      ),
    );

    return AppBar(
      toolbarHeight: 72,
      automaticallyImplyLeading: false,
      centerTitle: false,
      shape: homeSummary == null
          ? null
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
      leading: home
          ? null
          : BackButton(onPressed: back ?? () => Navigator.maybePop(context)),
      title: home
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                textDirection: TextDirection.ltr,
                children: api.locale == 'ar'
                    ? [notificationButton(), projectControl(), profileButton()]
                    : [profileButton(), projectControl(), notificationButton()],
              ),
            )
          : (titleContent ?? Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            )),
      actions: [if (!home && selectable) projectPicker()],
      bottom: homeSummary == null
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(252),
              child: homeSummary!,
            ),
    );
  }

  Widget projectPicker() => ValueListenableBuilder(
    valueListenable: api.project,
    builder: (ctx, value, _) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(ctx).width * .40),
      child: TextButton(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        onPressed: () async {
          final old = api.project.value.id;
          await chooseProject(ctx, api);
          if (ctx.mounted && old != api.project.value.id) afterChange?.call();
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                value.name.isEmpty
                    ? (api.locale == 'ar' ? 'كل المشاريع' : 'All projects')
                    : value.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    ),
  );
}

class _NotificationMenu extends StatefulWidget {
  const _NotificationMenu({required this.api});
  final TrackApi api;
  @override
  State<_NotificationMenu> createState() => _NotificationMenuState();
}

class _NotificationMenuState extends State<_NotificationMenu> {
  late Future<Map<String, dynamic>> page = fetch();
  bool saving = false;
  bool get ar => widget.api.locale == 'ar';
  Future<Map<String, dynamic>> fetch() async {
    try {
      return await widget.api.page('/api/v1/pages/notifications', force: true);
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
      rethrow;
    }
  }
  Future<void> read([Map? item]) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      if (item == null || item['read_at'] == null) {
        await widget.api.call('/api/commands', {
          'command': 'notification-read',
          'data': {if (item != null) 'id': item['id']},
        });
      }
      if (!mounted) return;
      if (item != null) {
        Navigator.pop(context, item['request_id']);
      } else {
        TrackToast.success(
          context,
          ar ? 'تم تحديد الإشعارات كمقروءة' : 'Notifications marked as read',
        );
        setState(() {
          page = fetch();
        });
      }
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 320),
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(10),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                ar ? 'الإشعارات' : 'Notifications',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TextButton(
              onPressed: saving ? null : () => read(),
              child: Text(ar ? 'قراءة الكل' : 'Mark all read'),
            ),
          ],
        ),
        FutureBuilder<Map<String, dynamic>>(
          future: page,
          builder: (ctx, state) {
            if (state.hasError)
              return TextButton(
                onPressed: () => setState(() {
                  page = fetch();
                }),
                child: Text(ar ? 'إعادة المحاولة' : 'Retry'),
              );
            if (!state.hasData)
              return const LinearProgressIndicator(minHeight: 2);
            final items = state.requireData['items'] as List;
            return Column(
              children: [
                if (items.isEmpty)
                  Text(ar ? 'لا توجد إشعارات' : 'No notifications'),
                for (final row in items.take(5))
                  ListTile(
                    dense: true,
                    leading: Icon(
                      row['read_at'] == null
                          ? Icons.mark_email_unread_outlined
                          : Icons.drafts_outlined,
                      size: 17,
                    ),
                    title: Text(
                      (ar
                          ? notificationsArabic
                          : notificationsEnglish)[row['type']],
                    ),
                    subtitle: Text(latinDigits(row['number'].toString())),
                    onTap: saving ? null : () => read(row),
                  ),
              ],
            );
          },
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'all'),
          child: Text(ar ? 'عرض كل الإشعارات' : 'View all notifications'),
        ),
      ],
    ),
  );
}
