class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.isDefault,
    required this.isArchived,
  });

  factory Category.fromMap(Map<String, Object?> map) => Category(
    id: map['id'] as int,
    name: map['name'] as String,
    type: map['category_type'] as String,
    isDefault: map['is_default'] == 1,
    isArchived: map['is_archived'] == 1,
  );

  final int id;
  final String name;
  final String type;
  final bool isDefault;
  final bool isArchived;
}
