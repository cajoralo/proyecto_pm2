import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product.dart';

class ProductRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<List<Product>> getProducts() async {
    final response = await _supabase
        .from('products')
        .select('''
          id,
          name,
          generic_name,
          description,
          laboratory,
          presentation,
          price,
          stock,
          minimum_stock,
          requires_prescription,
          image_url,
          category_id,
          is_active,
          categories (
            name
          )
        ''')
        .eq('is_active', true)
        .order('name');

    return (response as List)
        .map(
          (item) => Product.fromMap(
            item as Map<String, dynamic>,
          ),
        )
        .toList();
  }
}