import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';

class RepaymentEditor extends StatefulWidget {
  const RepaymentEditor({
    super.key,
    required this.loanId,
    required this.kind,
    required this.outstanding,
    required this.onSave,
    this.initial,
  });

  final int loanId;
  final LoanKind kind;
  final int outstanding;
  final Future<bool> Function(LedgerEntry repayment) onSave;
  final LedgerEntry? initial;

  @override
  State<RepaymentEditor> createState() => _RepaymentEditorState();
}

class _RepaymentEditorState extends State<RepaymentEditor> {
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
    final amount = Validators.parseAmount(_amount.text)!;
    final maxAmount = widget.initial == null
        ? widget.outstanding
        : widget.outstanding;
    if (amount > maxAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Repayment exceeds the outstanding amount'),
        ),
      );
      return;
    }
    final repayment = LedgerEntry(
      id: widget.initial?.id,
      type: widget.kind == LoanKind.receivable
          ? EntryType.receivableRepayment
          : EntryType.payableRepayment,
      amount: amount,
      date: date,
      createdAt: widget.initial?.createdAt,
      receivableId: widget.kind == LoanKind.receivable ? widget.loanId : null,
      payableId: widget.kind == LoanKind.payable ? widget.loanId : null,
    );
    final saved = await widget.onSave(repayment);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the repayment')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null ? 'Add repayment' : 'Edit repayment',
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
