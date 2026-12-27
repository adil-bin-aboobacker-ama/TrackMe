import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/ledger_entry.dart';

class SavingsMovementEditor extends StatefulWidget {
  const SavingsMovementEditor({
    super.key,
    required this.type,
    required this.onSave,
    this.initial,
  });

  final EntryType type;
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
    final saved = await widget.onSave(
      Validators.parseAmount(_amount.text)!,
      date,
    );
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
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
