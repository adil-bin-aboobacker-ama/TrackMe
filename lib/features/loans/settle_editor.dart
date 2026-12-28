import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../core/validation/validators.dart';
import '../../data/models/loan.dart';

/// Settles all, or part, of what one person owes or is owed.
class SettleEditor extends StatefulWidget {
  const SettleEditor({
    super.key,
    required this.kind,
    required this.personName,
    required this.outstanding,
    required this.onSave,
  });

  final LoanKind kind;
  final String personName;
  final int outstanding;
  final Future<bool> Function(int amount, DateTime date) onSave;

  @override
  State<SettleEditor> createState() => _SettleEditorState();
}

class _SettleEditorState extends State<SettleEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.outstanding}');
  DateTime _date = DateTime.now();
  bool _saving = false;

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
    if (_saving || !_formKey.currentState!.validate()) return;
    _saving = true;
    final now = DateTime.now();
    final saved = await widget.onSave(
      Validators.parseAmount(_amount.text)!,
      DateTime(_date.year, _date.month, _date.day, now.hour, now.minute),
    );
    _saving = false;
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the payment')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final receivable = widget.kind == LoanKind.receivable;
    final amount = Validators.parseAmount(_amount.text);
    final left = amount == null ? null : widget.outstanding - amount;
    return Scaffold(
      appBar: AppBar(title: const Text('Settle up')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              receivable
                  ? '${widget.personName} owes you '
                        '${Money.format(widget.outstanding)}'
                  : 'You owe ${widget.personName} '
                        '${Money.format(widget.outstanding)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                labelText: receivable ? 'Amount received' : 'Amount paid',
                prefixText: '₹ ',
                helperText: left == null || left < 0
                    ? null
                    : left == 0
                    ? 'This settles everything'
                    : '${Money.format(left)} will remain',
              ),
              onChanged: (_) => setState(() {}),
              validator: (value) =>
                  Validators.amount(value) ??
                  (Validators.parseAmount(value!)! > widget.outstanding
                      ? 'More than the outstanding amount'
                      : null),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateCodec.display(_date)),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save payment')),
          ],
        ),
      ),
    );
  }
}
