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
  final Future<bool> Function(int amount, DateTime date, bool writeOff) onSave;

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

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  /// What happens to money paid above the balance.
  String _extraMessage(int extra) => widget.kind == LoanKind.receivable
      ? '${Money.format(extra)} extra will be added to Payables, as money you '
            'owe ${widget.personName}.'
      : '${Money.format(extra)} extra will be added to Receivables, as money '
            '${widget.personName} owes you.';

  Future<void> _save({bool writeOff = false}) async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final amount = Validators.parseAmount(_amount.text)!;
    final extra = amount - widget.outstanding;
    _saving = true;
    var confirmed = true;
    if (writeOff) {
      if (extra > 0) {
        confirmed = false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You cannot write off more than is owed'),
          ),
        );
      } else {
        confirmed = await _confirm(
          'Write off ${Money.format(amount)}?',
          'The balance goes down, but it is not counted as money '
              '${widget.kind == LoanKind.receivable ? 'received' : 'paid'}.',
          'Write off',
        );
      }
    } else if (extra > 0) {
      confirmed = await _confirm(
        'More than the balance',
        _extraMessage(extra),
        'Save both',
      );
    }
    if (!confirmed || !mounted) {
      _saving = false;
      return;
    }
    final now = DateTime.now();
    final saved = await widget.onSave(
      amount,
      DateTime(_date.year, _date.month, _date.day, now.hour, now.minute),
      writeOff,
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
                helperMaxLines: 3,
                helperText: left == null
                    ? null
                    : left < 0
                    ? _extraMessage(-left)
                    : left == 0
                    ? 'This settles everything'
                    : '${Money.format(left)} will remain',
              ),
              onChanged: (_) => setState(() {}),
              validator: Validators.amount,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateCodec.display(_date)),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save payment')),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _save(writeOff: true),
              child: const Text('Write off instead'),
            ),
          ],
        ),
      ),
    );
  }
}
