import 'package:flutter/material.dart';

import '../../models/product.dart';
import '../../repositories/product_repository.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final ProductRepository _repository = ProductRepository();

  late Future<List<Product>> _productsFuture;

  @override
  void initState() {
    super.initState();
    _productsFuture = _repository.getProducts();
  }

  Future<void> _reloadProducts() async {
    setState(() {
      _productsFuture = _repository.getProducts();
    });

    await _productsFuture;
  }

  String getStockText(Product product) {
    if (product.stock == 0) {
      return 'Agotado';
    }

    if (product.stock <= product.minimumStock) {
      return 'Stock bajo: ${product.stock}';
    }

    return 'Disponible: ${product.stock}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicamentos'),
      ),
      body: FutureBuilder<List<Product>>(
        future: _productsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Error al cargar medicamentos:\n'
                  '${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final products = snapshot.data ?? [];

          if (products.isEmpty) {
            return const Center(
              child: Text('No hay medicamentos registrados'),
            );
          }

          return RefreshIndicator(
            onRefresh: _reloadProducts,
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: products.length,
              itemBuilder: (context, index) {
                final product = products[index];

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.medication),
                    ),
                    title: Text(product.name),
                    subtitle: Text(
                      '${product.categoryName ?? 'Sin categoría'}\n'
                      '${getStockText(product)}',
                    ),
                    isThreeLine: true,
                    trailing: Text(
                      '\$${product.price.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}