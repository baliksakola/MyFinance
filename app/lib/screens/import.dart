import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../importing/parser.dart';
import '../importing/reader.dart';
import '../providers.dart';
import '../widgets.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  String? _fileName;
  List<Sheet> _sheets = [];
  var _sheet = 0;
  var _header = 0;
  var _mapping = <Field, int>{};
  Parsed? _parsed;
  ImportCheck? _check;

  /// Baris duplikat yang tetap ingin diimpor.
  final _keep = <int>{};

  /// Saldo sekarang per rekening baru, diisi pengguna (opsional).
  final _current = <String, int>{};
  var _batches = <BatchInfo>[];
  var _busy = false;

  LedgerRepository get _repo => ref.read(repositoryProvider);

  @override
  void initState() {
    super.initState();
    _loadBatches();
  }

  Future<void> _loadBatches() async {
    final batches = await _repo.importBatches();
    if (mounted) setState(() => _batches = batches);
  }

  void _show(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    final failed = context.t.importFailed;
    setState(() => _busy = true);
    try {
      await action();
    } on LedgerError catch (e) {
      _show('$failed: ${e.message}');
    } catch (_) {
      _show(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick() => _run(() async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    final file = picked?.files.single;
    if (file?.bytes == null) return;
    await load(file!.name, file.bytes!);
  });

  Future<void> load(String name, Uint8List bytes) async {
    final sheets = readSpreadsheet(
      name,
      bytes,
    ).where((s) => s.rows.length > 1).toList();
    if (sheets.isEmpty || sheets.first.rows.length > maxRows + 10) {
      _show(sheets.isEmpty ? context.t.emptyFile : context.t.tooManyRows);
      return;
    }
    _fileName = name;
    _sheets = sheets;
    await _selectSheet(0);
  }

  Future<void> _selectSheet(int index) async {
    _sheet = index;
    _header = findHeader(_sheets[index].rows);
    _mapping = guessMapping(_sheets[index].rows[_header]);
    await _preview();
  }

  Future<void> _preview() async {
    final t = context.t;
    final parsed = parseRows(
      _sheets[_sheet].rows,
      _header,
      _mapping,
      defaultAccount: '',
      otherIncome: t.catOtherIncome,
      otherExpense: t.catOtherExpense,
    );
    final check = await _repo.checkImport(parsed.rows);
    if (!mounted) return;
    setState(() {
      _parsed = parsed;
      _check = check;
      _keep.clear();
      _current.clear();
    });
  }

  List<ImportRow> get _selected => [
    for (final row in _parsed!.rows)
      if (!_check!.duplicates.contains(row.line) || _keep.contains(row.line))
        row,
  ];

  Future<void> _import() => _run(() async {
    final opening = openingRows(_selected, _current);
    if (opening.negative.isNotEmpty) {
      _show(context.t.negativeOpening(opening.negative.join(', ')));
      return;
    }
    final rows = [...opening.rows, ..._selected];
    final done = context.t.importedAsDraft(rows.length);
    await _repo.importDrafts(_fileName!, rows);
    setState(() {
      _fileName = null;
      _parsed = null;
      _sheets = [];
    });
    _show(done);
    await _loadBatches();
  });

  Future<void> _batch(BatchInfo info, {required bool post}) => _run(() async {
    final t = context.t;
    final message = post
        ? t.confirmPostBatch(info.drafts)
        : t.confirmCancelBatch(info.drafts, info.posted);
    if (!await confirm(context, message)) return;
    post
        ? await _repo.postBatch(info.batch.id)
        : await _repo.cancelBatch(info.batch.id);
    await _loadBatches();
  });

  Future<void> _template() => _run(() async {
    final saved = context.t.saved;
    final data = await rootBundle.load(
      'assets/template/template-fintrack.xlsx',
    );
    final path = await FilePicker.platform.saveFile(
      fileName: 'template-fintrack.xlsx',
      bytes: data.buffer.asUint8List(),
    );
    if (path != null) _show(saved);
  });

  String _fieldLabel(Field f) {
    final t = context.t;
    return switch (f) {
      Field.date => t.date,
      Field.kind => t.accountType,
      Field.amount => t.amount,
      Field.income => t.income,
      Field.expense => t.expense,
      Field.account => t.account,
      Field.category => t.category,
      Field.target => t.toAccount,
      Field.description => t.descriptionColumn,
    };
  }

  String _problem(RowProblem p) {
    final t = context.t;
    return switch (p) {
      RowProblem.date => t.badDate,
      RowProblem.amount => t.invalidAmount,
      RowProblem.kind => t.badKind,
      RowProblem.account => t.noAccountColumn,
      RowProblem.category => t.category,
      RowProblem.target => t.badTarget,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final title = Theme.of(context).textTheme.titleMedium;
    final parsed = _parsed;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.importData, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(t.importHint),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.upload_file),
          label: Text(t.pickFile),
        ),
        TextButton(onPressed: _template, child: Text(t.saveTemplate)),
        if (_busy) const LinearProgressIndicator(),
        if (parsed != null) ...[
          const Divider(),
          Text(_fileName!, style: title),
          if (_sheets.length > 1)
            DropdownButton<int>(
              isExpanded: true,
              value: _sheet,
              items: [
                for (var i = 0; i < _sheets.length; i++)
                  DropdownMenuItem(value: i, child: Text(_sheets[i].name)),
              ],
              onChanged: (i) => _run(() => _selectSheet(i!)),
            ),
          ExpansionTile(
            title: Text(t.columnMapping),
            initiallyExpanded: parsed.rows.isEmpty,
            children: [
              for (final field in Field.values)
                Row(
                  children: [
                    Expanded(child: Text(_fieldLabel(field))),
                    Expanded(
                      child: DropdownButton<int>(
                        isExpanded: true,
                        value: _mapping[field] ?? -1,
                        items: [
                          const DropdownMenuItem(value: -1, child: Text('—')),
                          for (
                            var i = 0;
                            i < _sheets[_sheet].rows[_header].length;
                            i++
                          )
                            DropdownMenuItem(
                              value: i,
                              child: Text(
                                _sheets[_sheet].rows[_header][i],
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (i) => _run(() async {
                          i! < 0 ? _mapping.remove(field) : _mapping[field] = i;
                          await _preview();
                        }),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          Card(
            child: ListTile(
              title: Text(
                t.previewSummary(
                  parsed.rows.length,
                  parsed.problems.length,
                  _check!.duplicates.length,
                ),
              ),
            ),
          ),
          if (_check!.newAccounts.isNotEmpty)
            Text(t.willCreateAccounts(_check!.newAccounts.join(', '))),
          if (_check!.newCategories.isNotEmpty)
            Text(t.willCreateCategories(_check!.newCategories.join(', '))),
          if (_check!.newAccounts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(t.currentBalanceTitle, style: title),
            Text(t.currentBalanceHint),
            for (final name in _check!.newAccounts)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextFormField(
                  key: ValueKey('current-$_fileName-$_sheet-$name'),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: name,
                    prefixText: 'Rp ',
                    helperText: t.netInFile(
                      rupiah(
                        context,
                        netChange(_selected)[name.toLowerCase()] ?? 0,
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    final value = parseAmount(v);
                    value == null
                        ? _current.remove(name)
                        : _current[name] = value;
                  },
                ),
              ),
          ],
          for (final (line, problem) in parsed.problems.take(20))
            ListTile(
              dense: true,
              leading: const Icon(Icons.error_outline),
              title: Text(t.rowProblem(line, _problem(problem))),
            ),
          for (final row
              in parsed.rows
                  .where((r) => _check!.duplicates.contains(r.line))
                  .take(100))
            CheckboxListTile(
              value: _keep.contains(row.line),
              title: Text(t.duplicateRow(row.line)),
              subtitle: Text(
                '${row.date} · ${rupiah(context, row.amount)} · '
                '${row.description}',
              ),
              onChanged: (v) => setState(
                () => v! ? _keep.add(row.line) : _keep.remove(row.line),
              ),
            ),
          for (final row in _selected.take(5))
            ListTile(
              dense: true,
              title: Text(
                [
                  row.account,
                  row.category,
                  row.target,
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              subtitle: Text('${row.date} · ${row.description}'),
              trailing: Text(rupiah(context, row.amount)),
            ),
          FilledButton(
            onPressed: _selected.isEmpty ? null : _import,
            child: Text(t.saveAsDraft(_selected.length)),
          ),
        ],
        if (_batches.isNotEmpty) ...[
          const Divider(),
          Text(t.importHistory, style: title),
          for (final info in _batches)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.batch.fileName),
                    Text(t.batchStatus(info.total, info.drafts, info.posted)),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (info.drafts > 0)
                          FilledButton(
                            onPressed: () => _batch(info, post: true),
                            child: Text(t.postAll),
                          ),
                        if (info.drafts + info.posted > 0)
                          OutlinedButton(
                            onPressed: () => _batch(info, post: false),
                            child: Text(t.cancelBatch),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
