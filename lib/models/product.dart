class Product {
  final int id;
  final String name;
  final String? genericName;
  final String? description;
  final String? laboratory;
  final String? presentation;
  final double price;
  final int stock;
  final int minimumStock;
  final bool requiresPrescription;
  final String? imageUrl;
  final int? categoryId;
  final String? categoryName;
  final bool isActive;

  const Product({
    required this.id,
    required this.name,
    this.genericName,
    this.description,
    this.laboratory,
    this.presentation,
    required this.price,
    required this.stock,
    required this.minimumStock,
    required this.requiresPrescription,
    this.imageUrl,
    this.categoryId,
    this.categoryName,
    required this.isActive,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    final category = map['categories'] as Map<String, dynamic>?;

    return Product(
      id: map['id'] as int,
      name: map['name'] as String,
      genericName: map['generic_name'] as String?,
      description: map['description'] as String?,
      laboratory: map['laboratory'] as String?,
      presentation: map['presentation'] as String?,
      price: (map['price'] as num).toDouble(),
      stock: map['stock'] as int,
      minimumStock: map['minimum_stock'] as int,
      requiresPrescription:
          map['requires_prescription'] as bool? ?? false,
      imageUrl: map['image_url'] as String?,
      categoryId: map['category_id'] as int?,
      categoryName: category?['name'] as String?,
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}