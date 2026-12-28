import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/recurring_rule.dart';

class RecurringEditor extends StatefulWidget {
  const RecurringEditor({
    super.key,
    required this.categories,
    required this.onSave,
    this.initial,
  });

  /// Categories still in use, of both types.
  final List<Category> categories;
  final Future<bool> Function(RecurringRule rule) onSave;
  final RecurringRule? initial;

  @override
  State<RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<RecurringEditor> {
  final _formKey = GlobalKey<FormState>();
  late EntryType _type = widget.initial?.type ?? EntryType.expense;
  late int? _categoryId = widget.initial?.categoryId;
  late final _amount = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial!.amount}',
  );
  late final _notes = TextEditingController(text: widget.initial?.notes ?? '');
  late DateTime _date = widget.initial?.nextDue ?? DateTime.now();
  late int _day = widget.initial?.dayOfMonth ?? _date.day;

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final earliest = DateTime(now.year, now.month);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      // A date already past stays pickable while editing an overdue entry.
      firstDate: _date.isBefore(earliest) ? _date : earliest,
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _day = picked.day;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final notes = _notes.text.trim();
    final saved = await widget.onSave(
      RecurringRule(
        id: widget.initial?.id,
        type: _type,
        amount: Validators.parseAmount(_amount.text)!,
        categoryId: _categoryId!,
        dayOfMonth: _day,
        nextDue: DateTime(_date.year, _date.month, _date.day),
        notes: notes.isEmpty ? null : notes,
      ),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _type == EntryType.income ? 'income' : 'expense';
    final choices = widget.categories.where((c) => c.type == code).toList();
    final selected = choices.any((c) => c.id == _categoryId)
        ? _categoryId
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null ? 'New recurring' : 'Edit recurring',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<EntryType>(
              segments: const [
                ButtonSegment(value: EntryType.expense, label: Text('Expense')),
                ButtonSegment(value: EntryType.income, label: Text('Income')),
              ],
              selected: {_type},
              onSelectionChanged: (value) => setState(() {
                _type = value.first;
                _categoryId = null;
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
              validator: Validators.amount,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey(_type),
              initialValue: selected,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final category in choices)
                  DropdownMenuItem(
                    value: category.id,
                    child: Text(category.name),
                  ),
              ],
              onChanged: (value) => _categoryId = value,
              validator: (value) =>
                  value == null ? 'Choose a category' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Name or note (optional)',
                hintText: 'House rent',
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Next date: ${DateCodec.display(_date)}'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Repeats every month. If this month is already recorded, '
              'pick a date next month.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
