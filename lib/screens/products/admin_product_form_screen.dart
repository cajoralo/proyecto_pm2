import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminProductFormScreen extends StatefulWidget {
  final Map<String, dynamic>? product;

  const AdminProductFormScreen({
    super.key,
    this.product,
  });

  bool get isEditing => product != null;

  @override
  State<AdminProductFormScreen> createState() =>
      _AdminProductFormScreenState();
}

class _AdminProductFormScreenState
    extends State<AdminProductFormScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController =
      TextEditingController();
  final TextEditingController _genericNameController =
      TextEditingController();
  final TextEditingController _descriptionController =
      TextEditingController();
  final TextEditingController _laboratoryController =
      TextEditingController();
  final TextEditingController _presentationController =
      TextEditingController();
  final TextEditingController _priceController =
      TextEditingController();
  final TextEditingController _stockController =
      TextEditingController();
  final TextEditingController _minimumStockController =
      TextEditingController();
  final TextEditingController _imageUrlController =
      TextEditingController();

  List<Map<String, dynamic>> _categories = [];

  int? _selectedCategoryId;

  bool _requiresPrescription = false;
  bool _isActive = true;
  bool _isLoadingCategories = true;
  bool _isSaving = false;

  String? _categoryError;

  @override
  void initState() {
    super.initState();
    _fillProductData();
    _loadCategories();
  }

  void _fillProductData() {
    final product = widget.product;

    if (product == null) {
      return;
    }

    _nameController.text = product['name']?.toString() ?? '';
    _genericNameController.text =
        product['generic_name']?.toString() ?? '';
    _descriptionController.text =
        product['description']?.toString() ?? '';
    _laboratoryController.text =
        product['laboratory']?.toString() ?? '';
    _presentationController.text =
        product['presentation']?.toString() ?? '';
    _priceController.text = product['price']?.toString() ?? '';
    _stockController.text = product['stock']?.toString() ?? '0';
    _minimumStockController.text =
        product['minimum_stock']?.toString() ?? '0';
    _imageUrlController.text =
        product['image_url']?.toString() ?? '';

    _selectedCategoryId = int.tryParse(
      product['category_id']?.toString() ?? '',
    );

    _requiresPrescription =
        product['requires_prescription'] == true;
    _isActive = product['is_active'] == true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _genericNameController.dispose();
    _descriptionController.dispose();
    _laboratoryController.dispose();
    _presentationController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _minimumStockController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final response = await _client
          .from('categories')
          .select('id, name')
          .eq('is_active', true)
          .order('name');

      if (!mounted) {
        return;
      }

      setState(() {
        _categories = List<Map<String, dynamic>>.from(response);
        _isLoadingCategories = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoadingCategories = false;
        _categoryError = 'No se pudieron cargar las categorías.';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar categorías: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio';
    }

    return null;
  }

  String? _priceValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Ingrese el precio';
    }

    final price = double.tryParse(
      value.trim().replaceAll(',', '.'),
    );

    if (price == null) {
      return 'Ingrese un precio válido';
    }

    if (price < 0) {
      return 'El precio no puede ser negativo';
    }

    return null;
  }

  String? _integerValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio';
    }

    final number = int.tryParse(value.trim());

    if (number == null) {
      return 'Ingrese un número entero';
    }

    if (number < 0) {
      return 'El valor no puede ser negativo';
    }

    return null;
  }

  Future<void> _saveProduct() async {
    FocusScope.of(context).unfocus();

    final formIsValid =
        _formKey.currentState?.validate() ?? false;

    if (_selectedCategoryId == null) {
      setState(() {
        _categoryError = 'Seleccione una categoría';
      });
    } else {
      setState(() {
        _categoryError = null;
      });
    }

    if (!formIsValid || _selectedCategoryId == null) {
      return;
    }

    final price = double.parse(
      _priceController.text.trim().replaceAll(',', '.'),
    );
    final stock = int.parse(_stockController.text.trim());
    final minimumStock =
        int.parse(_minimumStockController.text.trim());

    final productData = <String, dynamic>{
      'name': _nameController.text.trim(),
      'generic_name': _genericNameController.text.trim().isEmpty
          ? null
          : _genericNameController.text.trim(),
      'description': _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      'laboratory': _laboratoryController.text.trim().isEmpty
          ? null
          : _laboratoryController.text.trim(),
      'presentation': _presentationController.text.trim().isEmpty
          ? null
          : _presentationController.text.trim(),
      'price': price,
      'stock': stock,
      'minimum_stock': minimumStock,
      'requires_prescription': _requiresPrescription,
      'image_url': _imageUrlController.text.trim().isEmpty
          ? null
          : _imageUrlController.text.trim(),
      'category_id': _selectedCategoryId,
      'is_active': _isActive,
      'updated_at': DateTime.now().toIso8601String(),
    };

    setState(() {
      _isSaving = true;
    });

    try {
      late final List<dynamic> savedRows;

      if (widget.isEditing) {
        final productId = widget.product!['id'];

        savedRows = await _client
            .from('products')
            .update(productData)
            .eq('id', productId)
            .select('id, name');
      } else {
        savedRows = await _client
            .from('products')
            .insert(productData)
            .select('id, name');
      }

      if (!mounted) {
        return;
      }

      if (savedRows.isEmpty) {
        throw Exception(
          widget.isEditing
              ? 'Supabase no permitió actualizar el producto.'
              : 'Supabase no permitió crear el producto.',
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isEditing
                ? 'Producto actualizado correctamente.'
                : 'Producto creado correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de Supabase: ${error.message}'),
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
            widget.isEditing
                ? 'No se pudo actualizar el producto: $error'
                : 'No se pudo guardar el producto: $error',
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }
  @override
Widget build(BuildContext context) {
  final screenWidth = MediaQuery.sizeOf(context).width;
  final isWide = screenWidth >= 900;

  InputDecoration fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
    String? errorText,
    String? prefixText,
    bool alignLabelWithHint = false,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: errorText,
      prefixText: prefixText,
      alignLabelWithHint: alignLabelWithHint,
      prefixIcon: Icon(
        icon,
        color: const Color(0xff146C43),
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 18,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xffD8E3DE),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xffD8E3DE),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xff146C43),
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Colors.red,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Colors.red,
          width: 2,
        ),
      ),
    );
  }

  Widget sectionTitle({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xffE8F7F2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            color: const Color(0xff146C43),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xff1F2937),
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(
                      color: const Color(0xff6B7280),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget sectionCard({
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffE1EAE6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: child,
    );
  }

  return Scaffold(
    appBar: AppBar(
      title: Text(
        widget.isEditing ? 'Editar producto' : 'Nuevo producto',
        style: const TextStyle(
          fontWeight: FontWeight.w700,
        ),
      ),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    body: SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 32 : 16,
            vertical: 22,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 1100,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xffEAF8F3),
                            Color(0xffF8FCFA),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: const Icon(
                              Icons.medication_outlined,
                              color: Color(0xff146C43),
                              size: 30,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.isEditing
                                      ? 'Editar medicamento'
                                      : 'Registrar medicamento',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontWeight:
                                            FontWeight.w800,
                                      ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  widget.isEditing
                                      ? 'Actualiza los datos del producto seleccionado.'
                                      : 'Completa la información para agregarlo al catálogo.',
                                  style: const TextStyle(
                                    color: Color(0xff6B7280),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    sectionCard(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          sectionTitle(
                            title: 'Información del medicamento',
                            subtitle:
                                'Datos principales del producto.',
                            icon: Icons.medication_outlined,
                          ),
                          const SizedBox(height: 22),

                          TextFormField(
                            controller: _nameController,
                            validator: _requiredValidator,
                            textCapitalization:
                                TextCapitalization.words,
                            decoration: fieldDecoration(
                              label: 'Nombre del producto *',
                              icon: Icons.medication_outlined,
                            ),
                          ),
                          const SizedBox(height: 16),

                          TextFormField(
                            controller: _genericNameController,
                            textCapitalization:
                                TextCapitalization.words,
                            decoration: fieldDecoration(
                              label: 'Nombre genérico',
                              icon: Icons.science_outlined,
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (isWide)
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller:
                                        _laboratoryController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: fieldDecoration(
                                      label: 'Laboratorio',
                                      icon:
                                          Icons.business_outlined,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TextFormField(
                                    controller:
                                        _presentationController,
                                    textCapitalization:
                                        TextCapitalization
                                            .sentences,
                                    decoration: fieldDecoration(
                                      label: 'Presentación',
                                      hint:
                                          'Ejemplo: Caja de 20 tabletas',
                                      icon: Icons
                                          .inventory_2_outlined,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            TextFormField(
                              controller:
                                  _laboratoryController,
                              textCapitalization:
                                  TextCapitalization.words,
                              decoration: fieldDecoration(
                                label: 'Laboratorio',
                                icon: Icons.business_outlined,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller:
                                  _presentationController,
                              textCapitalization:
                                  TextCapitalization.sentences,
                              decoration: fieldDecoration(
                                label: 'Presentación',
                                hint:
                                    'Ejemplo: Caja de 20 tabletas',
                                icon:
                                    Icons.inventory_2_outlined,
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _descriptionController,
                            minLines: 4,
                            maxLines: 5,
                            textCapitalization:
                                TextCapitalization.sentences,
                            decoration: fieldDecoration(
                              label: 'Descripción',
                              icon: Icons.description_outlined,
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (_isLoadingCategories)
                            const Padding(
                              padding:
                                  EdgeInsets.symmetric(vertical: 18),
                              child: Center(
                                child:
                                    CircularProgressIndicator(),
                              ),
                            )
                          else
                            DropdownButtonFormField<int>(
                              initialValue:
                                  _selectedCategoryId,
                              decoration: fieldDecoration(
                                label: 'Categoría *',
                                icon: Icons.category_outlined,
                                errorText: _categoryError,
                              ),
                              items:
                                  _categories.map((category) {
                                return DropdownMenuItem<int>(
                                  value: category['id'] as int,
                                  child: Text(
                                    category['name']
                                            ?.toString() ??
                                        'Sin nombre',
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() {
                                  _selectedCategoryId =
                                      value;
                                  _categoryError = null;
                                });
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    sectionCard(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          sectionTitle(
                            title: 'Precio e inventario',
                            subtitle:
                                'Valores comerciales y existencias.',
                            icon:
                                Icons.inventory_2_outlined,
                          ),
                          const SizedBox(height: 22),

                          if (isWide)
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller:
                                        _priceController,
                                    validator:
                                        _priceValidator,
                                    keyboardType:
                                        const TextInputType
                                            .numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration:
                                        fieldDecoration(
                                      label: 'Precio *',
                                      icon: Icons
                                          .attach_money_outlined,
                                      prefixText: '\$ ',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TextFormField(
                                    controller:
                                        _stockController,
                                    validator:
                                        _integerValidator,
                                    keyboardType:
                                        TextInputType.number,
                                    decoration:
                                        fieldDecoration(
                                      label: 'Stock actual *',
                                      icon: Icons
                                          .inventory_outlined,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TextFormField(
                                    controller:
                                        _minimumStockController,
                                    validator:
                                        _integerValidator,
                                    keyboardType:
                                        TextInputType.number,
                                    decoration:
                                        fieldDecoration(
                                      label: 'Stock mínimo *',
                                      icon: Icons
                                          .warning_amber_outlined,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            TextFormField(
                              controller:
                                  _priceController,
                              validator: _priceValidator,
                              keyboardType:
                                  const TextInputType
                                      .numberWithOptions(
                                decimal: true,
                              ),
                              decoration: fieldDecoration(
                                label: 'Precio *',
                                icon:
                                    Icons.attach_money_outlined,
                                prefixText: '\$ ',
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller:
                                  _stockController,
                              validator: _integerValidator,
                              keyboardType:
                                  TextInputType.number,
                              decoration: fieldDecoration(
                                label: 'Stock actual *',
                                icon:
                                    Icons.inventory_outlined,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller:
                                  _minimumStockController,
                              validator: _integerValidator,
                              keyboardType:
                                  TextInputType.number,
                              decoration: fieldDecoration(
                                label: 'Stock mínimo *',
                                icon: Icons
                                    .warning_amber_outlined,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    sectionCard(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          sectionTitle(
                            title: 'Imagen y configuración',
                            subtitle:
                                'Visibilidad y requisitos del producto.',
                            icon: Icons.settings_outlined,
                          ),
                          const SizedBox(height: 22),

                          TextFormField(
                            controller: _imageUrlController,
                            keyboardType: TextInputType.url,
                            decoration: fieldDecoration(
                              label: 'URL de la imagen',
                              hint: 'https://...',
                              icon: Icons.image_outlined,
                            ),
                          ),
                          const SizedBox(height: 14),

                          Container(
                            decoration: BoxDecoration(
                              color:
                                  const Color(0xffF8FAF9),
                              borderRadius:
                                  BorderRadius.circular(16),
                            ),
                            child: SwitchListTile(
                              value: _requiresPrescription,
                              activeColor:
                                  const Color(0xff146C43),
                              onChanged: (value) {
                                setState(() {
                                  _requiresPrescription =
                                      value;
                                });
                              },
                              title: const Text(
                                'Requiere receta médica',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'El cliente verá una advertencia.',
                              ),
                              secondary: const Icon(
                                Icons.receipt_long_outlined,
                                color: Color(0xff146C43),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          Container(
                            decoration: BoxDecoration(
                              color:
                                  const Color(0xffF8FAF9),
                              borderRadius:
                                  BorderRadius.circular(16),
                            ),
                            child: SwitchListTile(
                              value: _isActive,
                              activeColor:
                                  const Color(0xff146C43),
                              onChanged: (value) {
                                setState(() {
                                  _isActive = value;
                                });
                              },
                              title: const Text(
                                'Producto activo',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Los productos activos pueden mostrarse al cliente.',
                              ),
                              secondary: const Icon(
                                Icons.visibility_outlined,
                                color: Color(0xff146C43),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSaving
                                ? null
                                : () =>
                                    Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              minimumSize:
                                  const Size.fromHeight(54),
                              side: const BorderSide(
                                color: Color(0xffCBD5D1),
                              ),
                              shape:
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text('Cancelar'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: _isSaving
                                ? null
                                : _saveProduct,
                            style: FilledButton.styleFrom(
                              minimumSize:
                                  const Size.fromHeight(54),
                              backgroundColor:
                                  const Color(0xff146C43),
                              shape:
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(16),
                              ),
                            ),
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.save_outlined,
                                  ),
                            label: Text(
                              _isSaving
                                  ? 'Guardando...'
                                  : widget.isEditing
                                      ? 'Actualizar producto'
                                      : 'Guardar producto',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
}
