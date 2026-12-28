import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/validation/validators.dart';
import '../../data/models/category.dart';
import 'category_controller.dart';

class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({super.key, this.initialType = 'expense'});

  final String initialType;

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialType == 'income' ? 1 : 0,
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _createCategory(String type) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) => Navigator.pop(dialogContext, controller.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || Validators.requiredText(name) != null) return;
    final saved = await ref
        .read(categoriesProvider.notifier)
        .create(name, type);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Category created' : 'Could not create category'),
      ),
    );
  }

  Future<void> _renameCategory(Category category) async {
    final controller = TextEditingController(text: category.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (name == null || Validators.requiredText(name) != null) return;
    final saved = await ref
        .read(categoriesProvider.notifier)
        .rename(category.id, name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Category renamed' : 'Could not rename category'),
      ),
    );
  }

  Future<void> _deleteCategory(
    Category category,
    List<Category> categories,
  ) async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category?'),
        content: const Text(
          'Reassign existing entries or archive the category.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'archive'),
            child: const Text('Archive'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'reassign'),
            child: const Text('Reassign'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == null) return;
    if (action == 'archive') {
      final saved = await ref
          .read(categoriesProvider.notifier)
          .archive(category.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved ? 'Category archived' : 'Could not archive category',
          ),
        ),
      );
      return;
    }

    final choices = categories
        .where(
          (c) => c.id != category.id && c.type == category.type && !c.isArchived,
        )
        .toList();
    if (choices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create another category before reassigning entries'),
        ),
      );
      return;
    }
    int reassignToId = choices.first.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Reassign entries'),
          content: DropdownButtonFormField<int>(
            initialValue: reassignToId,
            items: choices
                .map(
                  (choice) => DropdownMenuItem(
                    value: choice.id,
                    child: Text(choice.name),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setDialogState(() => reassignToId = value);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reassign and delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (confirmed != true) return;
    final saved = await ref
        .read(categoriesProvider.notifier)
        .delete(category.id, reassignToId: reassignToId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Category deleted' : 'Could not delete category'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Expense'),
            Tab(text: 'Income'),
          ],
        ),
      ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load categories')),
        data: (categories) => TabBarView(
          controller: _tabs,
          children: [
            _CategoryTab(
              type: 'expense',
              categories: categories,
              onCreate: () => _createCategory('expense'),
              onRename: _renameCategory,
              onDelete: (category) => _deleteCategory(category, categories),
            ),
            _CategoryTab(
              type: 'income',
              categories: categories,
              onCreate: () => _createCategory('income'),
              onRename: _renameCategory,
              onDelete: (category) => _deleteCategory(category, categories),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.type,
    required this.categories,
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  final String type;
  final List<Category> categories;
  final VoidCallback onCreate;
  final ValueChanged<Category> onRename;
  final ValueChanged<Category> onDelete;

  @override
  Widget build(BuildContext context) {
    final items = categories
        .where((category) => category.type == type && !category.isArchived)
        .toList();
    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final category = items[index];
            return ListTile(
              title: Text(category.name),
              subtitle: category.isDefault ? const Text('Default') : null,
              trailing: category.isDefault
                  ? null
                  : PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'rename') {
                          onRename(category);
                        } else if (value == 'delete') {
                          onDelete(category);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
            );
          },
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('Category'),
          ),
        ),
      ],
    );
  }
}
