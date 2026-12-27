import 'package:flutter/material.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/savings_goal.dart';

class SavingsGoalEditor extends StatefulWidget {
  const SavingsGoalEditor({super.key, required this.onSave, this.initial});

  final Future<bool> Function({
    required String name,
    required int targetAmount,
    required int openingSaved,
    DateTime? targetDate,
  })
  onSave;
  final SavingsGoal? initial;

  @override
  State<SavingsGoalEditor> createState() => _SavingsGoalEditorState();
}

class _SavingsGoalEditorState extends State<SavingsGoalEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _target;
  late final TextEditingController _opening;
  DateTime? _targetDate;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name ?? '');
    _target = TextEditingController(
      text: widget.initial == null
          ? ''
          : widget.initial!.targetAmount.toString(),
    );
    _opening = TextEditingController(text: '0');
    _targetDate = widget.initial?.targetDate;
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _chooseTargetDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await widget.onSave(
      name: _name.text,
      targetAmount: Validators.parseAmount(_target.text)!,
      openingSaved: widget.initial == null
          ? Validators.parseAmount(_opening.text) ?? 0
          : 0,
      targetDate: _targetDate,
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the savings goal')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null ? 'Add savings goal' : 'Edit savings goal',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Goal name'),
              validator: Validators.requiredText,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _target,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target amount',
                prefixText: '₹ ',
              ),
              validator: Validators.amount,
            ),
            if (widget.initial == null) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _opening,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Opening saved amount',
                  prefixText: '₹ ',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final amount = int.tryParse(value.trim());
                  if (amount == null || amount < 0) {
                    return 'Enter a whole amount of zero or more';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _chooseTargetDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                _targetDate == null
                    ? 'Target date (optional)'
                    : DateCodec.display(_targetDate!),
              ),
            ),
            if (_targetDate != null)
              TextButton(
                onPressed: () => setState(() => _targetDate = null),
                child: const Text('Clear target date'),
              ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
