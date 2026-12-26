import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

import '../../../services/utang_export_service.dart';
import '../../../services/app_refresh_controller.dart';
import '../../../core/formatters/number_format.dart';

Future<void> openUtangExport(
  BuildContext context,
  UtangExportService service, {
  int? customerId,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => UtangExportScreen(service: service, customerId: customerId),
  ),
);

class UtangExportScreen extends StatefulWidget {
  const UtangExportScreen({super.key, required this.service, this.customerId});
  final UtangExportService service;
  final int? customerId;
  @override
  State<UtangExportScreen> createState() => _ExportState();
}

class _ExportState extends State<UtangExportScreen> {
  late UtangExportKind kind = widget.customerId == null
      ? UtangExportKind.summary
      : UtangExportKind.individual;
  late int? customerId = widget.customerId;
  late Future<UtangExportSnapshot> data = widget.service.snapshot();
  bool all = false, busy = false;
  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> preview() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final snapshot = await widget.service.snapshot();
      if (kind == UtangExportKind.individual && customerId == null) {
        message('Select a customer.');
        return;
      }
      final pdf = await widget.service.generate(
        snapshot,
        kind,
        allCustomers: all,
        customerId: customerId,
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _Preview(
            service: widget.service,
            snapshot: snapshot,
            kind: kind,
            all: all,
            pdf: pdf,
          ),
        ),
      );
    } catch (_) {
      message('Could not prepare the PDF. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Export UTANG')),
    body: FutureBuilder<UtangExportSnapshot>(
      future: data,
      builder: (context, result) {
        if (result.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => data = widget.service.snapshot()),
              child: const Text('Could not load records. Retry'),
            ),
          );
        }
        if (!result.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final snapshot = result.data!;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Outstanding UTANG ${standardMoney(snapshot.outstanding)}',
                ),
                Text(
                  '${snapshot.owing} customers with balances, including archived accounts',
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<UtangExportKind>(
                  initialValue: kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Document'),
                  items: const [
                    DropdownMenuItem(
                      value: UtangExportKind.summary,
                      child: Text('UTANG Summary'),
                    ),
                    DropdownMenuItem(
                      value: UtangExportKind.detailed,
                      child: Text('Detailed UTANG Report'),
                    ),
                    DropdownMenuItem(
                      value: UtangExportKind.individual,
                      child: Text('Individual Statement'),
                    ),
                  ],
                  onChanged: busy || widget.customerId != null
                      ? null
                      : (value) => setState(() => kind = value!),
                ),
                if (kind == UtangExportKind.detailed)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Include fully paid customers'),
                    subtitle: const Text(
                      'Includes active and archived accounts',
                    ),
                    value: all,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => all = value),
                  ),
                if (kind == UtangExportKind.individual) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    initialValue: customerId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Customer'),
                    items: snapshot.customers
                        .map(
                          (c) => DropdownMenuItem(
                            value: c['id'] as int,
                            child: Text(
                              '${c['full_name']}${c['is_archived'] == 1 ? ' (Archived)' : ''} · #${c['id']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: busy || widget.customerId != null
                        ? null
                        : (value) => setState(() => customerId = value),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'TindaSari PH stores your records locally on your device. Regularly export and save your UTANG records outside your device to protect them against device loss, damage, or accidental data deletion.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'These documents contain private customer financial information. Share only with trusted recipients. Keep using ZIP Backup & Restore for complete application recovery.',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: busy ? null : preview,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: Text(busy ? 'Preparing PDF…' : 'Preview PDF'),
                ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.service,
    required this.snapshot,
    required this.kind,
    required this.all,
    required this.pdf,
  });
  final UtangExportService service;
  final UtangExportSnapshot snapshot;
  final UtangExportKind kind;
  final bool all;
  final UtangPdf pdf;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  bool busy = false;
  String get filename =>
      'TindaSari_UTANG_${widget.kind.name}_${widget.snapshot.at.millisecondsSinceEpoch}.pdf';
  Future<void> perform(String action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      widget.service.authorize();
      var record = false;
      if (action == 'Save') {
        record =
            await FilePicker.saveFile(
              dialogTitle: 'Save UTANG PDF',
              fileName: filename,
              type: FileType.custom,
              allowedExtensions: ['pdf'],
              bytes: widget.pdf.bytes,
            ) !=
            null;
      } else if (action == 'Share') {
        await Printing.sharePdf(bytes: widget.pdf.bytes, filename: filename);
        if (!mounted) return;
        record =
            await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Did you save or send the PDF?'),
                content: const Text(
                  'Only mark this export if you completed sharing. TindaSari cannot confirm that another app stored or delivered it.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Not completed'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Mark exported'),
                  ),
                ],
              ),
            ) ==
            true;
      } else {
        await Printing.layoutPdf(
          onLayout: (_) async => widget.pdf.bytes,
          name: filename,
          format: PdfPageFormat.a4,
          dynamicLayout: false,
        );
      }
      if (!mounted) return;
      if (record) {
        await widget.service.recordExport(
          widget.snapshot,
          widget.kind,
          widget.all,
          action,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Export recorded. Keep a copy outside this device.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not complete the action. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('UTANG PDF')),
    body: SafeArea(
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final action in ['Save', 'Share', 'Print'])
                  TextButton(
                    onPressed: busy ? null : () => perform(action),
                    child: Text(action == 'Save' ? 'Save PDF' : action),
                  ),
              ],
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          Expanded(child: UtangPagePreview(pdf: widget.pdf)),
        ],
      ),
    ),
  );
}

class UtangExportCard extends StatefulWidget {
  const UtangExportCard({
    super.key,
    required this.service,
    this.compact = false,
    this.inHeader = false,
  });
  final UtangExportService service;
  final bool compact;
  final bool inHeader;
  @override
  State<UtangExportCard> createState() => _CardState();
}

class _CardState extends State<UtangExportCard> {
  late Future<(UtangExportSnapshot, Map<String, dynamic>?)> data;
  Future<(UtangExportSnapshot, Map<String, dynamic>?)> load() async =>
      (await widget.service.snapshot(), await widget.service.lastExport());
  void refresh() {
    if (mounted) setState(() => data = load());
  }

  @override
  void initState() {
    super.initState();
    data = load();
    AppRefreshController.instance.addListener(refresh);
  }

  @override
  void dispose() {
    AppRefreshController.instance.removeListener(refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.compact
      ? FutureBuilder<(UtangExportSnapshot, Map<String, dynamic>?)>(
          future: data,
          builder: (context, result) {
            final snapshot = result.data?.$1, last = result.data?.$2;
            final label = result.hasError
                ? 'Status unavailable'
                : snapshot == null
                ? 'Checking export…'
                : last == null
                ? 'Never exported'
                : last['fingerprint'] == snapshot.fingerprint
                ? 'Up to date'
                : 'Records changed';
            return Padding(
              padding: widget.inHeader
                  ? const EdgeInsets.symmetric(horizontal: 8)
                  : const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await openUtangExport(context, widget.service);
                      refresh();
                    },
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('Export UTANG'),
                  ),
                ],
              ),
            );
          },
        )
      : Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FutureBuilder<(UtangExportSnapshot, Map<String, dynamic>?)>(
              future: data,
              builder: (context, result) {
                final s = result.data?.$1, last = result.data?.$2;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Protect Your UTANG Records',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (s != null) ...[
                      Text(
                        '${standardMoney(s.outstanding)} · ${s.owing} customers with balances',
                      ),
                      Text(
                        last == null
                            ? 'Never Exported'
                            : last['fingerprint'] == s.fingerprint
                            ? 'Up to Date'
                            : 'Records Changed',
                      ),
                      if (last != null)
                        Text(
                          'Last Export · ${exportDate(DateTime.parse(last['at'] as String))} · ${last['kind']}',
                        ),
                    ] else if (result.hasError)
                      TextButton(
                        onPressed: refresh,
                        child: const Text(
                          'Could not check export status. Retry',
                        ),
                      )
                    else
                      const LinearProgressIndicator(),
                    const Text(
                      'Export status describes your records. It does not confirm an external backup.',
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => openUtangExport(context, widget.service),
                      child: const Text('Export UTANG Records'),
                    ),
                  ],
                );
              },
            ),
          ),
        );
}

/// Android queues a full RGBA buffer for every requested page. Request only
/// one at a time, independent of tablet resolution and document length.
class UtangPagePreview extends StatefulWidget {
  const UtangPagePreview({super.key, required this.pdf});
  final UtangPdf pdf;

  @override
  State<UtangPagePreview> createState() => _UtangPagePreviewState();
}

class _UtangPagePreviewState extends State<UtangPagePreview> {
  ui.Image? image;
  int page = 0;
  bool loading = false, failed = false;

  @override
  void initState() {
    super.initState();
    render(0);
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  Future<void> render(int index) async {
    if (loading || index < 0 || index >= widget.pdf.pageCount) return;
    final previous = image;
    setState(() {
      image = null;
      page = index;
      loading = true;
      failed = false;
    });
    previous?.dispose();
    try {
      // A4 at 108 dpi is about 4.3 MiB per buffer. Save/share/print keep
      // the original full-resolution PDF, never this screen image.
      final raster = await Printing.raster(
        widget.pdf.bytes,
        pages: [index],
        dpi: 108,
      ).single;
      if (!mounted) return;
      final next = await raster.toImage();
      if (!mounted) {
        next.dispose();
        return;
      }
      setState(() => image = next);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (widget.pdf.pageCount > 1)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous page',
              onPressed: loading || page == 0 ? null : () => render(page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Flexible(
              child: Text('Page ${page + 1} of ${widget.pdf.pageCount}'),
            ),
            IconButton(
              tooltip: 'Next page',
              onPressed: loading || page + 1 == widget.pdf.pageCount
                  ? null
                  : () => render(page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      Expanded(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : failed
            ? Center(
                child: TextButton(
                  onPressed: () => render(page),
                  child: const Text(
                    'Preview unavailable. Retry or use Save PDF.',
                  ),
                ),
              )
            : InteractiveViewer(
                key: ValueKey(page),
                maxScale: 5,
                child: SizedBox.expand(
                  child: RawImage(image: image, fit: BoxFit.contain),
                ),
              ),
      ),
    ],
  );
}
