import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:printing/printing.dart' show Printing, PdfPreviewCustom;
import 'page_motion.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'api.dart';
import 'track_header.dart';
import 'track_widgets.dart';

const documents = MethodChannel('online.beyondtrack.app/device');
Map<String, String> headers(TrackApi api) {
  if (api.session == null) throw StateError('Session expired');
  return {
    'Origin': TrackApi.origin.origin,
    'Cookie': '__Host-bt=${api.session}; bt-locale=${api.locale}',
  };
}

Future<void> saveDownload(
  BuildContext context,
  TrackApi api,
  Uri uri,
  String name,
  String mime,
) async {
  try {
    final request = http.Request('GET', TrackApi.origin.resolveUri(uri))
      ..followRedirects = false
      ..headers.addAll(headers(api));
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode != 200)
      throw ApiFailure(response.statusCode, 'HTTP ${response.statusCode}');
    if (!context.mounted) return;
    api.pickingFile = true;
    try {
      await documents.invokeMethod('saveFile', {
        'bytes': response.bodyBytes,
        'name': name,
        'mime': mime,
      });
    } finally {
      api.pickingFile = false;
    }
  } catch (e) {
    if (context.mounted) TrackToast.error(context, e.toString());
  }
}

Widget pdfButton(String label, VoidCallback? action) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 8),
  child: Center(
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: .18),
        foregroundColor: Colors.white,
      ),
      onPressed: action,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 6),
          const Icon(Icons.local_printshop_outlined, size: 18),
        ],
      ),
    ),
  ),
);

class DocumentTable {
  const DocumentTable(this.title, this.headers, this.rows);
  final String title;
  final List<String> headers;
  final List<List<dynamic>> rows;
}

String documentHtml(
  String title,
  bool rtl,
  String logo,
  Map<String, dynamic> details,
  List<DocumentTable> tables, {
  required String fontCss,
}) {
  String escape(dynamic v) => const HtmlEscape().convert(
    latinDigits(v == null || v.toString().isEmpty ? '—' : v.toString()),
  );
  final body = StringBuffer();
  final fields = details.entries.toList();
  body.write('<table class="meta"><tbody>');
  for (var i = 0; i < fields.length; i += 2) {
    body.write('<tr>');
    for (final field in fields.skip(i).take(2)) {
      body.write(
        '<th>${escape(field.key)}</th><td>${escape(field.value)}</td>',
      );
    }
    if (i + 1 == fields.length) body.write('<td colspan="2"></td>');
    body.write('</tr>');
  }
  body.write('</tbody></table>');
  for (final table in tables) {
    body.write('<h2>${escape(table.title)}</h2><table><thead><tr>');
    for (final h in table.headers) {
      body.write('<th>${escape(h)}</th>');
    }
    body.write('</tr></thead><tbody>');
    for (final row in table.rows) {
      body.write('<tr>');
      for (final cell in row) {
        body.write('<td>${escape(cell)}</td>');
      }
      body.write('</tr>');
    }
    body.write('</tbody></table>');
  }
  return '''<!DOCTYPE html><html lang="${rtl ? 'ar' : 'en'}" dir="${rtl ? 'rtl' : 'ltr'}"><meta charset="utf-8"><style>
  $fontCss
  @page{size:A4 portrait; margin:14mm}*{box-sizing:border-box}body{font:12px "Track",sans-serif;color:#111;margin:0}
  header{display:flex;align-items:center;justify-content:space-between;border-bottom:2px solid #111;padding-bottom:10px;margin-bottom:12px}
  header svg{width:112px;height:44px}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}th,h1,h2{font-weight:600}h1{font-size:21px;margin:0}h2{font-size:15px;margin:18px 0 5px;break-after:avoid}
  table{width:100%;border-collapse:collapse;line-height:1.5}thead{display:table-header-group}tr{break-inside:avoid}
  th,td{text-align:start;padding:5px 7px;border:1px solid #bbb;overflow-wrap:anywhere;white-space:pre-wrap}th{background:#eee}.meta th{width:15%}.meta td{width:35%}
  </style><header><h1>${escape(title)}</h1>$logo</header>$body</html>''';
}

Future<void> previewDocument(
  BuildContext context,
  TrackApi api,
  String title,
  Map<String, dynamic> details,
  List<DocumentTable> tables,
) async {
  try {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final session = api.session;
    final rtl = api.locale == 'ar';
    final asset = await rootBundle.loadString('assets/brand/logo.svg');
    final family = rtl ? 'IBMPlexSansArabic' : 'IBMPlexSans';
    final faces = await Future.wait([
      for (final weight in ['Regular', 'SemiBold'])
        rootBundle
            .load('assets/fonts/$family-$weight.ttf')
            .then(
              (data) =>
                  '@font-face{font-family:Track;font-weight:${weight == 'Regular' ? 400 : 600};src:url(data:font/ttf;base64,${base64Encode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes))}) format("truetype")}',
            ),
    ]);
    if (!context.mounted ||
        api.session != session ||
        ModalRoute.isCurrentOf(context) == false)
      return;
    final html = documentHtml(
      title,
      rtl,
      asset.substring(asset.indexOf('<svg')),
      details,
      tables,
      fontCss:
          faces.join() +
          (defaultTargetPlatform == TargetPlatform.android
              ? '@page{@bottom-left{content:counter(page) " / " counter(pages);font:9pt Track}}'
              : ''),
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      await Navigator.of(context).push(
        trackPageRoute<void>(
          context,
          builder: (_) =>
              _DocumentPreview(title: title, html: html, arabic: rtl),
        ),
      );
    } else {
      await documents.invokeMethod('previewDocument', {
        'dark': dark,
        'title': title,
        'rtl': rtl,
        'html': html,
      });
    }
  } catch (e) {
    if (context.mounted) TrackToast.error(context, e.toString());
  }
}

class _DocumentPreview extends StatefulWidget {
  const _DocumentPreview({
    required this.title,
    required this.html,
    required this.arabic,
  });
  final String title, html;
  final bool arabic;
  @override
  State<_DocumentPreview> createState() => _DocumentPreviewState();
}

class _DocumentPreviewState extends State<_DocumentPreview>
    with WidgetsBindingObserver {
  late final Future<Uint8List> pdf;
  bool busy = false;
  String t(String ar, String en) => widget.arabic ? ar : en;
  String get filename {
    final name = widget.title
        .replaceAll(RegExp(r'[\/\\:*?"<>|\x00-\x1f]'), '-')
        .trim();
    return (name.isEmpty
            ? 'BEYOND TRACK'
            : String.fromCharCodes(name.runes.take(60))) +
        '.pdf';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Use Android WebView's print layout for the same embedded fonts, SVG and
    // page breaks as the iPhone template. All actions reuse the preview bytes.
    pdf = Printing.convertHtml(
      html: widget.html,
    ).timeout(const Duration(seconds: 45));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted)
        TrackToast.error(
          context,
          t('تعذّر تصدير الملف', 'Unable to export the PDF'),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Center(
      child: Text(t('تعذّر إعداد الملف', 'Unable to prepare PDF')),
    );
    return FutureBuilder<Uint8List>(
      future: pdf,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            leading: const CloseButton(),
            title: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (bytes != null) ...[
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: busy
                      ? null
                      : () => run(
                          () => documents.invokeMethod<void>('saveFile', {
                            'bytes': bytes,
                            'name': filename,
                            'mime': 'application/pdf',
                          }),
                        ),
                  child: Text(t('حفظ', 'Save')),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          await Printing.sharePdf(
                            bytes: bytes,
                            filename: filename,
                          );
                        }),
                  child: Text(t('مشاركة', 'Share')),
                ),
                IconButton(
                  tooltip: t('طباعة', 'Print'),
                  icon: const Icon(Icons.print_outlined),
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          await Printing.layoutPdf(
                            name: filename,
                            dynamicLayout: false,
                            onLayout: (_) => bytes,
                          );
                        }),
                ),
              ],
            ],
          ),
          body: snapshot.hasError
              ? error
              : bytes == null
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  child: PdfPreviewCustom(
                    build: (_) => bytes,
                    scrollViewDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                    ),
                    onError: (_, _) => error,
                  ),
                ),
        );
      },
    );
  }
}

class ImportBoq extends StatefulWidget {
  const ImportBoq({super.key, required this.api});
  final TrackApi api;
  @override
  State<ImportBoq> createState() => _ImportBoqState();
}

class _ImportBoqState extends State<ImportBoq> {
  List rows = [];
  bool valid = false, busy = false;
  String t(String a, String b) => widget.api.locale == 'ar' ? a : b;
  Future<void> submit({bool commit = false, List? edited}) async {
    if (busy) return;
    final api = widget.api, project = widget.api.project.value.id;
    if (project.isEmpty) return;
    setState(() => busy = true);
    try {
      final req =
          http.MultipartRequest('POST', TrackApi.origin.resolve('/api/import'))
            ..followRedirects = false
            ..headers.addAll(headers(api))
            ..fields['projectId'] = project;
      if (!commit) req.fields['preview'] = 'true';
      if (commit || edited != null) {
        req.fields['rows'] = jsonEncode(
          edited ?? rows.map((r) => r['values']).toList(),
        );
      } else {
        api.pickingFile = true;
        XFile? file;
        try {
          file = await openFile(
            acceptedTypeGroups: [
              const XTypeGroup(
                label: 'Excel / CSV',
                uniformTypeIdentifiers: [
                  'public.comma-separated-values-text',
                  'com.microsoft.excel.xls',
                  'org.openxmlformats.spreadsheetml.sheet',
                ],
                mimeTypes: [
                  'text/csv',
                  'application/vnd.ms-excel',
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                  'text/comma-separated-values',
                ],
              ),
            ],
          );
        } finally {
          api.pickingFile = false;
        }
        if (file == null || !mounted) return;
        if (await file.length() > 4 * 1024 * 1024)
          throw StateError(t('الحد الأقصى 4 ميغابايت', 'Maximum 4 MB'));
        req.files.add(
          http.MultipartFile.fromBytes(
            'file',
            await file.readAsBytes(),
            filename: file.name,
          ),
        );
      }
      final res = await http.Response.fromStream(await req.send());
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode != 200)
        throw ApiFailure(
          res.statusCode,
          data['error'] ?? 'HTTP ${res.statusCode}',
        );
      if (!mounted) return;
      if (commit) {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        rows = data['items'];
        valid = data['valid'];
      });
    } catch (e) {
      if (mounted) TrackToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: TrackHeader(
      api: widget.api,
      title: t('استيراد جدول الكميات', 'Import BOQ'),
      selectable: !busy && rows.isEmpty,
    ),
    body: ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: rows.length + 1,
      itemBuilder: (ctx, i) {
        if (i == 0)
          return Column(
            children: [
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => saveDownload(
                        context,
                        widget.api,
                        Uri(path: '/api/import'),
                        'materials-template.xlsx',
                        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                      ),
                child: Text(t('تنزيل النموذج', 'Download template')),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                onPressed: busy ? null : () => submit(),
                label: Text(
                  t('اختيار ملف Excel أو CSV', 'Choose Excel or CSV file'),
                ),
              ),
              if (rows.isNotEmpty)
                FilledButton(
                  onPressed: busy || !valid ? null : () => submit(commit: true),
                  child: Text(t('تأكيد الاستيراد', 'Confirm import')),
                ),
              if (busy) const LinearProgressIndicator(),
            ],
          );
        final r = rows[i - 1];
        final state = {
          'new': t('جديد', 'New'),
          'existing': t('موجود', 'Existing'),
          'duplicate': t('مكرر', 'Duplicate'),
          'error': t('خطأ', 'Error'),
        };
        return ListTile(
          title: Text((r['values'] as List).where((v) => v != '').join(' · ')),
          subtitle: Text(state[r['status']] ?? ''),
          trailing: IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: busy
                ? null
                : () => submit(
                    edited: [
                      for (var j = 0; j < rows.length; j++)
                        if (j != i - 1) rows[j]['values'],
                    ],
                  ),
          ),
        );
      },
    ),
  );
}
