import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';

class SavingsMovementEditor extends StatefulWidget {
  const SavingsMovementEditor({
    super.key,
    required this.type,
    required this.goalId,
    required this.onSave,
    this.existing = const [],
    this.initial,
  });

  final EntryType type;
  final int goalId;

  /// The goal's saved history, used to warn about duplicates.
  final List<LedgerEntry> existing;
  final Future<bool> Function(int amount, DateTime date) onSave;
  final LedgerEntry? initial;

  @override
  State<SavingsMovementEditor> createState() => _SavingsMovementEditorState();
}

class _SavingsMovementEditorState extends State<SavingsMovementEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.initial == null ? '' : widget.initial!.amount.toString(),
    );
    _date = widget.initial?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked == null) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      );
    });
  }

  Future<void> _chooseTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (picked == null) return;
    setState(() {
      _date = DateTime(
        _date.year,
        _date.month,
        _date.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<bool> _confirmDuplicate() async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Possible duplicate'),
        content: const Text(
          'An entry with the same amount already exists on this date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save anyway'),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final date = _date;
    final futureError = Validators.notFuture(date);
    if (futureError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(futureError)));
      return;
    }
    final amount = Validators.parseAmount(_amount.text)!;
    final candidate = LedgerEntry(
      id: widget.initial?.id,
      type: widget.type,
      amount: amount,
      date: date,
      savingsGoalId: widget.goalId,
    );
    if (isPotentialDuplicate(candidate, widget.existing)) {
      if (!await _confirmDuplicate() || !mounted) return;
    }
    final saved = await widget.onSave(amount, date);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the savings movement')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDeposit = widget.type == EntryType.savingsDeposit;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null
              ? (isDeposit ? 'Add deposit' : 'Add withdrawal')
              : (isDeposit ? 'Edit deposit' : 'Edit withdrawal'),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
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
            OutlinedButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateCodec.display(_date)),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseTime,
              icon: const Icon(Icons.schedule),
              label: Text(TimeOfDay.fromDateTime(_date).format(context)),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
