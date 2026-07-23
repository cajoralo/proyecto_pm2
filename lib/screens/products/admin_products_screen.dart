import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'admin_product_form_screen.dart';

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() =>
      _AdminProductsScreenState();
}

class _AdminProductsScreenState
    extends State<AdminProductsScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _searchController =
      TextEditingController();

  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filteredProducts = [];

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _searchController.addListener(_filterProducts);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterProducts);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _client
          .from('products')
          .select(
            'id, name, generic_name, description, laboratory, '
            'presentation, price, stock, minimum_stock, '
            'requires_prescription, image_url, category_id, '
            'is_active, created_at, updated_at',
          )
          .order('name');

      final products = List<Map<String, dynamic>>.from(response);

      if (!mounted) {
        return;
      }

      setState(() {
        _products = products;
        _filteredProducts = products;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = 'No se pudieron cargar los productos: $error';
        _isLoading = false;
      });
    }
  }

  void _filterProducts() {
    final query = _searchController.text.trim().toLowerCase();

    setState(() {
      if (query.isEmpty) {
        _filteredProducts = List<Map<String, dynamic>>.from(
          _products,
        );
        return;
      }

      _filteredProducts = _products.where((product) {
        final name =
            product['name']?.toString().toLowerCase() ?? '';

        final genericName =
            product['generic_name']
                ?.toString()
                .toLowerCase() ??
            '';

        final laboratory =
            product['laboratory']
                ?.toString()
                .toLowerCase() ??
            '';

        return name.contains(query) ||
            genericName.contains(query) ||
            laboratory.contains(query);
      }).toList();
    });
  }

  Future<void> _toggleProductStatus(
  Map<String, dynamic> product,
) async {
  final productId = product['id'];
  final currentStatus = product['is_active'] == true;
  final newStatus = !currentStatus;
  final productName =
      product['name']?.toString() ?? 'Producto';

  try {
    final updatedRows = await _client
        .from('products')
        .update({
          'is_active': newStatus,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', productId)
        .select('id, is_active');

    if (!mounted) {
      return;
    }

    if (updatedRows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Supabase no permitió modificar el producto. '
            'Debemos configurar los permisos del administrador.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      product['is_active'] = newStatus;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          newStatus
              ? '$productName fue activado.'
              : '$productName fue desactivado.',
        ),
        backgroundColor: Colors.green,
      ),
    );

    await _loadProducts();
  } on PostgrestException catch (error) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Error de Supabase: ${error.message}',
        ),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 6),
      ),
    );
  } catch (error) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'No se pudo cambiar el estado: $error',
        ),
        backgroundColor: Colors.red,
      ),
    );
  }
}

  Future<void> _openNewProductForm() async {
  final productCreated = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => const AdminProductFormScreen(),
    ),
  );

  if (productCreated == true) {
    await _loadProducts();
  }
}

  Future<void> _openEditProduct(
  Map<String, dynamic> product,
) async {
  final productUpdated =
      await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => AdminProductFormScreen(
        product: product,
      ),
    ),
  );

  if (productUpdated == true) {
    await _loadProducts();
  }
}

  String _formatPrice(dynamic value) {
    final price = double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;

    return price.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de productos'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loadProducts,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewProductForm,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo producto'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadProducts,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Buscar medicamento...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xff146C43),
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 18,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                      color: Color(0xffDDE5E2),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                      color: Color(0xff146C43),
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_errorMessage != null)
                _ErrorView(
                  message: _errorMessage!,
                  onRetry: _loadProducts,
                )
              else if (_filteredProducts.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 64,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No se encontraron productos.',
                          style: TextStyle(fontSize: 17),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Text(
                  '${_filteredProducts.length} producto(s)',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),

                ..._filteredProducts.map((product) {
                  return _ProductCard(
                    product: product,
                    priceText: _formatPrice(
                      product['price'],
                    ),
                    onEdit: () {
                      _openEditProduct(product);
                    },
                    onToggleStatus: () {
                      _toggleProductStatus(product);
                    },
                  );
                }),
                const SizedBox(height: 90),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final String priceText;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;

  const _ProductCard({
    required this.product,
    required this.priceText,
    required this.onEdit,
    required this.onToggleStatus,
  });

  @override
  Widget build(BuildContext context) {
    final name =
        product['name']?.toString() ?? 'Sin nombre';

    final genericName =
        product['generic_name']?.toString() ?? '';

    final laboratory =
        product['laboratory']?.toString() ?? '';

    final presentation =
        product['presentation']?.toString() ?? '';

    final stock =
        int.tryParse(product['stock']?.toString() ?? '') ??
            0;

    final minimumStock = int.tryParse(
          product['minimum_stock']?.toString() ?? '',
        ) ??
        0;

    final requiresPrescription =
        product['requires_prescription'] == true;

    final isActive = product['is_active'] == true;

    final imageUrl =
        product['image_url']?.toString().trim() ?? '';

    final lowStock = stock <= minimumStock;

    return Container(
  margin: const EdgeInsets.only(bottom: 16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(
      color: const Color(0xffE3ECE8),
    ),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.05),
        blurRadius: 16,
        offset: const Offset(0, 7),
      ),
    ],
  ),
  child: Padding(
    padding: const EdgeInsets.all(18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProductImage(imageUrl: imageUrl),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: const Color(0xff1F2937),
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(isActive: isActive),
                ],
              ),

              if (genericName.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  genericName,
                  style: const TextStyle(
                    color: Color(0xff6B7280),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],

              const SizedBox(height: 12),

              Wrap(
                spacing: 14,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '\$$priceText',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff146C43),
                    ),
                  ),
                  Text(
                    'Stock: $stock',
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Mínimo: $minimumStock',
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

              if (laboratory.isNotEmpty ||
                  presentation.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  [
                    if (laboratory.isNotEmpty) laboratory,
                    if (presentation.isNotEmpty) presentation,
                  ].join(' · '),
                  style: const TextStyle(
                    color: Color(0xff4B5563),
                  ),
                ),
              ],

              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (lowStock)
                    Chip(
                      backgroundColor:
                          const Color(0xffFFF4E5),
                      side: BorderSide.none,
                      avatar: const Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: Color(0xffB45309),
                      ),
                      label: const Text(
                        'Stock bajo',
                        style: TextStyle(
                          color: Color(0xff92400E),
                        ),
                      ),
                    ),
                  if (requiresPrescription)
                    Chip(
                      backgroundColor:
                          const Color(0xffEEF2FF),
                      side: BorderSide.none,
                      avatar: const Icon(
                        Icons.description_outlined,
                        size: 18,
                        color: Color(0xff4338CA),
                      ),
                      label: const Text(
                        'Requiere receta',
                        style: TextStyle(
                          color: Color(0xff3730A3),
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 12),

              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          const Color(0xff146C43),
                      side: const BorderSide(
                        color: Color(0xff146C43),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onToggleStatus,
                    style: FilledButton.styleFrom(
                      foregroundColor: isActive
                          ? const Color(0xff6B4F00)
                          : const Color(0xff146C43),
                      backgroundColor: isActive
                          ? const Color(0xffFFF3CD)
                          : const Color(0xffE8F7F2),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    label: Text(
                      isActive ? 'Desactivar' : 'Activar',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  ),
);
  }
}

class _ProductImage extends StatelessWidget {
  final String imageUrl;

  const _ProductImage({
    required this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 90,
      height: 90,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl.isEmpty
          ? const Icon(
              Icons.medication_outlined,
              size: 42,
              color: Colors.grey,
            )
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (
                context,
                error,
                stackTrace,
              ) {
                return const Icon(
                  Icons.broken_image_outlined,
                  size: 42,
                  color: Colors.grey,
                );
              },
            ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool isActive;

  const _StatusChip({
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(
        isActive ? 'Activo' : 'Inactivo',
      ),
      avatar: Icon(
        isActive
            ? Icons.check_circle_outline
            : Icons.cancel_outlined,
        size: 18,
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.error_outline,
              size: 60,
              color: Colors.red,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}