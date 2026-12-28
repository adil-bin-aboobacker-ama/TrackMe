import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/validation/validators.dart';
import '../../data/models/calculations.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import 'ui.dart';

class LedgerEntryEditor extends ConsumerStatefulWidget {
  const LedgerEntryEditor({
    super.key,
    required this.title,
    required this.type,
    required this.categories,
    required this.existingEntries,
    required this.onSave,
    this.initial,
  });

  final String title;
  final EntryType type;
  final List<Category> categories;
  final List<LedgerEntry> existingEntries;
  final LedgerEntry? initial;
  final Future<bool> Function(LedgerEntry entry) onSave;

  /// Popped as the route result when the user taps delete while editing.
  static const String deleteRequested = 'delete';

  @override
  ConsumerState<LedgerEntryEditor> createState() => _LedgerEntryEditorState();
}

class _LedgerEntryEditorState extends ConsumerState<LedgerEntryEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  late DateTime _date;
  late TimeOfDay _time;
  int? _categoryId;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final now = DateTime.now();
    _amount = TextEditingController(
      text: initial == null ? '' : initial.amount.toString(),
    );
    _notes = TextEditingController(text: initial?.notes ?? '');
    _date = initial?.date ?? now;
    _time = initial == null
        ? TimeOfDay(hour: now.hour, minute: now.minute)
        : TimeOfDay(hour: initial.date.hour, minute: initial.date.minute);
    _categoryId = initial?.categoryId ?? _choices.firstOrNull?.id;
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Archived categories are offered only to the entry already using one.
  List<Category> get _choices => widget.categories
      .where((c) => !c.isArchived || c.id == widget.initial?.categoryId)
      .toList();

  DateTime get _selectedDate =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _chooseTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Choose a category')));
      return;
    }
    final candidate = LedgerEntry(
      id: widget.initial?.id,
      type: widget.type,
      amount: Validators.parseAmount(_amount.text)!,
      date: _selectedDate,
      categoryId: _categoryId,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      createdAt: widget.initial?.createdAt,
    );
    final futureError = Validators.notFuture(candidate.date);
    if (futureError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(futureError)));
      return;
    }
    if (isPotentialDuplicate(candidate, widget.existingEntries)) {
      final continueSave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Possible duplicate'),
          content: const Text(
            'An entry with the same amount, date and category already exists.',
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
    final saved = await widget.onSave(candidate);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save the entry')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.initial != null)
            IconButton(
              tooltip: 'Delete entry',
              icon: const Icon(Icons.delete_outline),
              onPressed: () =>
                  Navigator.pop(context, LedgerEntryEditor.deleteRequested),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _amount,
                    autofocus: widget.initial == null,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount',
                      prefixText: '₹ ',
                    ),
                    validator: Validators.amount,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Category',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisExtent: 92,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                    itemCount: _choices.length,
                    itemBuilder: (context, index) {
                      final category = _choices[index];
                      return _CategoryTile(
                        name: category.name,
                        selected: category.id == _categoryId,
                        onTap: () =>
                            setState(() => _categoryId = category.id),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _chooseDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(DateCodec.display(_date)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _chooseTime,
                          icon: const Icon(Icons.schedule_outlined),
                          label: Text(_time.format(context)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _notes,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
            // Pinned, so it stays in reach above the keyboard.
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _save,
                    child: const Text('Save'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = categoryColor(name);
    final accent = colors.brightness == Brightness.dark
        ? Color.lerp(base, Colors.white, 0.45)!
        : base;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.14)
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? accent : colors.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(categoryIcon(name), color: accent),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
