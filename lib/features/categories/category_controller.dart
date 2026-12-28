import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/category.dart';
import '../../data/repositories/category_repository.dart';

final categoriesProvider =
    AsyncNotifierProvider.autoDispose<CategoriesController, List<Category>>(
      CategoriesController.new,
    );

class CategoriesController extends AsyncNotifier<List<Category>> {
  @override
  Future<List<Category>> build() => ref
      .read(categoryRepositoryProvider)
      .list(includeArchived: true);

  Future<bool> create(String name, String type) async {
    try {
      await ref.read(categoryRepositoryProvider).create(name: name, type: type);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> rename(int id, String name) async {
    try {
      await ref.read(categoryRepositoryProvider).rename(id, name);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> archive(int id) async {
    try {
      await ref.read(categoryRepositoryProvider).archive(id);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(int id, {int? reassignToId}) async {
    try {
      await ref
          .read(categoryRepositoryProvider)
          .delete(id, reassignToId: reassignToId);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refresh() async {
    state = AsyncData(
      await ref.read(categoryRepositoryProvider).list(includeArchived: true),
    );
  }
}
