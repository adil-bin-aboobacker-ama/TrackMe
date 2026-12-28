import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/date_ranges.dart';
import '../../core/validation/validators.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';

class LoanEntryEditor extends StatefulWidget {
  const LoanEntryEditor({
    super.key,
    required this.title,
    required this.kind,
    required this.existingLoans,
    required this.onSave,
    this.initial,
    this.personName,
    this.knownNames = const [],
  });

  final String title;
  final LoanKind kind;
  final List<Loan> existingLoans;
  final Future<bool> Function(String personName, LedgerEntry entry) onSave;
  final Loan? initial;

  /// Set when adding to, or editing for, a known person; the name is fixed.
  final String? personName;

  /// People already recorded, offered so a name is not spelled two ways.
  final List<String> knownNames;

  @override
  State<LoanEntryEditor> createState() => _LoanEntryEditorState();
}

class _LoanEntryEditorState extends State<LoanEntryEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _person;
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _person = TextEditingController(
      text: initial?.personName ?? widget.personName ?? '',
    );
    _amount = TextEditingController(
      text: initial == null ? '' : initial.original.toString(),
    );
    _notes = TextEditingController(text: initial?.notes ?? '');
    _date = initial?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<String> get _suggestions {
    if (widget.personName != null || widget.initial != null) return const [];
    final typed = _person.text.trim().toLowerCase();
    return widget.knownNames
        .where((name) {
          final lower = name.toLowerCase();
          return lower != typed && lower.contains(typed);
        })
        .take(5)
        .toList();
  }

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final date = DateTime(
      _date.year,
      _date.month,
      _date.day,
      TimeOfDay.now().hour,
      TimeOfDay.now().minute,
    );
    final futureError = Validators.notFuture(date);
    if (futureError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(futureError)));
      return;
    }
    final entry = LedgerEntry(
      id: widget.initial?.originalEntry.id,
      type: widget.kind == LoanKind.receivable
          ? EntryType.moneyLent
          : EntryType.moneyBorrowed,
      amount: Validators.parseAmount(_amount.text)!,
      date: date,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      createdAt: widget.initial?.originalEntry.createdAt,
      receivableId: widget.kind == LoanKind.receivable
          ? widget.initial?.id
          : null,
      payableId: widget.kind == LoanKind.payable ? widget.initial?.id : null,
    );

    if (widget.initial == null) {
      final duplicate = widget.existingLoans.any(
        (loan) =>
            loan.original == entry.amount &&
            DateRange.day(loan.date).contains(entry.date) &&
            loan.personName.trim().toLowerCase() ==
                _person.text.trim().toLowerCase(),
      );
      if (duplicate) {
        final continueSave = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Possible duplicate'),
            content: const Text(
              'A loan with the same person, amount and date already exists.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Add anyway'),
              ),
            ],
          ),
        );
        if (continueSave != true) return;
      }
    }

    final saved = await widget.onSave(_person.text, entry);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save the loan')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _person,
              readOnly: widget.personName != null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Person name'),
              validator: Validators.requiredText,
              onChanged: (_) => setState(() {}),
            ),
            if (_suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final name in _suggestions)
                      ActionChip(
                        label: Text(name),
                        onPressed: () => setState(() => _person.text = name),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              autofocus: widget.personName != null && widget.initial == null,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
              validator: Validators.amount,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateCodec.display(_date)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
