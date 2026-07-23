import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AdminInventoryScreen extends StatefulWidget {
  const AdminInventoryScreen({super.key});

  @override
  State<AdminInventoryScreen> createState() =>
      _AdminInventoryScreenState();
}

class _AdminInventoryScreenState extends State<AdminInventoryScreen> {
  static const String _documentsBucket = 'inventory-documents';

  static const List<String> _documentTypes = [
    'Factura',
    'Nota de venta',
    'Orden de compra',
    'Guía de remisión',
    'Comprobante interno',
    'Otro',
  ];

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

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
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final response = await _client
          .from('products')
          .select(
            'id, name, generic_name, laboratory, presentation, '
            'stock, minimum_stock, image_url, is_active',
          )
          .order('name');

      if (!mounted) return;

      setState(() {
        _products = List<Map<String, dynamic>>.from(response);
        _filteredProducts =
            List<Map<String, dynamic>>.from(_products);
        _isLoading = false;
      });

      _filterProducts();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'No se pudo cargar el inventario: $error';
        _isLoading = false;
      });
    }
  }

  void _filterProducts() {
    final query = _searchController.text.trim().toLowerCase();

    if (!mounted) return;

    setState(() {
      if (query.isEmpty) {
        _filteredProducts =
            List<Map<String, dynamic>>.from(_products);
        return;
      }

      _filteredProducts = _products.where((product) {
        final name =
            product['name']?.toString().toLowerCase() ?? '';
        final generic =
            product['generic_name']?.toString().toLowerCase() ?? '';
        final laboratory =
            product['laboratory']?.toString().toLowerCase() ?? '';

        return name.contains(query) ||
            generic.contains(query) ||
            laboratory.contains(query);
      }).toList();
    });
  }

  InputDecoration _fieldDecoration({
    required BuildContext context,
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    final colors = Theme.of(context).colorScheme;

    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: colors.primary,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: colors.error,
          width: 2,
        ),
      ),
    );
  }

  Future<void> _registerMovement(
    Map<String, dynamic> product,
    bool isEntry,
  ) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MovementFormSheet(
        client: _client,
        bucketName: _documentsBucket,
        documentTypes: _documentTypes,
        product: product,
        isEntry: isEntry,
        fieldDecoration: _fieldDecoration,
      ),
    );

    if (saved == true) {
      await _loadProducts();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEntry
                ? 'Entrada registrada correctamente.'
                : 'Salida registrada correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _showHistory(Map<String, dynamic> product) async {
    try {
      final response = await _client
          .from('stock_movements')
          .select(
            'movement_type, quantity, previous_stock, new_stock, '
            'reason, reference, document_type, document_number, '
            'person_or_company, document_url, document_name, created_at',
          )
          .eq('product_id', product['id'])
          .order('created_at', ascending: false)
          .limit(50);

      if (!mounted) return;

      final movements = List<Map<String, dynamic>>.from(response);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _HistorySheet(
          client: _client,
          bucketName: _documentsBucket,
          product: product,
          movements: movements,
        ),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el historial: $error'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Widget _buildSummaryCard(int lowStockCount) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: colors.primary,
              child: Icon(
                Icons.inventory_2_outlined,
                color: colors.onPrimary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resumen de inventario',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_products.length} productos registrados',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: lowStockCount > 0
                    ? colors.errorContainer
                    : colors.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(
                    '$lowStockCount',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: lowStockCount > 0
                          ? colors.onErrorContainer
                          : colors.onSecondaryContainer,
                    ),
                  ),
                  Text(
                    'Stock bajo',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: lowStockCount > 0
                          ? colors.onErrorContainer
                          : colors.onSecondaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final stock =
        int.tryParse(product['stock']?.toString() ?? '') ?? 0;
    final minimum =
        int.tryParse(product['minimum_stock']?.toString() ?? '') ?? 0;
    final lowStock = stock <= minimum;
    final imageUrl = product['image_url']?.toString().trim() ?? '';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 430;

            final productInfo = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product['name']?.toString() ?? 'Sin nombre',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    product['generic_name']?.toString().trim(),
                    product['presentation']?.toString().trim(),
                  ]
                      .where((value) =>
                          value != null && value.isNotEmpty)
                      .join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if ((product['laboratory']?.toString().trim() ?? '')
                    .isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    product['laboratory'].toString(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            );

            final image = Container(
              width: compact ? 78 : 92,
              height: compact ? 78 : 92,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: imageUrl.isEmpty
                  ? Icon(
                      Icons.medication_outlined,
                      color: colors.primary,
                      size: 38,
                    )
                  : Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder:
                          (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;

                        return const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.broken_image_outlined,
                        color: colors.primary,
                        size: 38,
                      ),
                    ),
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: productInfo),
                    const SizedBox(width: 12),
                    image,
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _InfoChip(
                      icon: Icons.inventory_2_outlined,
                      label: 'Stock: $stock',
                      backgroundColor: lowStock
                          ? colors.errorContainer
                          : colors.secondaryContainer,
                      foregroundColor: lowStock
                          ? colors.onErrorContainer
                          : colors.onSecondaryContainer,
                    ),
                    _InfoChip(
                      icon: Icons.flag_outlined,
                      label: 'Mínimo: $minimum',
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                    ),
                    if (lowStock)
                      _InfoChip(
                        icon: Icons.warning_amber_rounded,
                        label: 'Stock bajo',
                        backgroundColor: colors.errorContainer,
                        foregroundColor: colors.onErrorContainer,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (compact)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            _registerMovement(product, true),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Registrar entrada'),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: stock > 0
                            ? () => _registerMovement(product, false)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                        label: const Text('Registrar salida'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _showHistory(product),
                        icon: const Icon(Icons.history_rounded),
                        label: const Text('Ver historial'),
                      ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            _registerMovement(product, true),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Entrada'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: stock > 0
                            ? () => _registerMovement(product, false)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                        label: const Text('Salida'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _showHistory(product),
                        icon: const Icon(Icons.history_rounded),
                        label: const Text('Historial'),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lowStockCount = _products.where((product) {
      final stock =
          int.tryParse(product['stock']?.toString() ?? '') ?? 0;
      final minimum =
          int.tryParse(product['minimum_stock']?.toString() ?? '') ?? 0;
      return stock <= minimum;
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de inventario'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _isLoading ? null : _loadProducts,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadProducts,
        child: ListView(
          keyboardDismissBehavior:
              ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _buildSummaryCard(lowStockCount),
            const SizedBox(height: 14),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: _fieldDecoration(
                context: context,
                label: 'Buscar producto',
                hint: 'Nombre, genérico o laboratorio',
                icon: Icons.search_rounded,
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: _searchController.clear,
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 50),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_errorMessage != null)
              _ErrorCard(
                message: _errorMessage!,
                onRetry: _loadProducts,
              )
            else if (_filteredProducts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(Icons.search_off_rounded, size: 56),
                    SizedBox(height: 12),
                    Text('No se encontraron productos.'),
                  ],
                ),
              )
            else
              ..._filteredProducts.map(_buildProductCard),
          ],
        ),
      ),
    );
  }
}

class _MovementFormSheet extends StatefulWidget {
  const _MovementFormSheet({
    required this.client,
    required this.bucketName,
    required this.documentTypes,
    required this.product,
    required this.isEntry,
    required this.fieldDecoration,
  });

  final SupabaseClient client;
  final String bucketName;
  final List<String> documentTypes;
  final Map<String, dynamic> product;
  final bool isEntry;
  final InputDecoration Function({
    required BuildContext context,
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) fieldDecoration;

  @override
  State<_MovementFormSheet> createState() =>
      _MovementFormSheetState();
}

class _MovementFormSheetState extends State<_MovementFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _quantityController =
      TextEditingController();
  final TextEditingController _reasonController =
      TextEditingController();
  final TextEditingController _personController =
      TextEditingController();
  final TextEditingController _documentNumberController =
      TextEditingController();
  final TextEditingController _referenceController =
      TextEditingController();

  String? _documentType;
  PlatformFile? _selectedFile;
  bool _saving = false;
  String? _fileError;

  int get _currentStock =>
      int.tryParse(widget.product['stock']?.toString() ?? '') ?? 0;

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    _personController.dispose();
    _documentNumberController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        allowMultiple: false,
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;

      if (file.bytes == null) {
        setState(() {
          _fileError =
              'No se pudo leer el archivo. Intente seleccionarlo nuevamente.';
        });
        return;
      }

      if (!file.name.toLowerCase().endsWith('.pdf')) {
        setState(() {
          _fileError = 'El documento debe estar en formato PDF.';
        });
        return;
      }

      const maxBytes = 5 * 1024 * 1024;

      if (file.size > maxBytes) {
        setState(() {
          _fileError = 'El PDF no puede superar los 5 MB.';
        });
        return;
      }

      setState(() {
        _selectedFile = file;
        _fileError = null;
      });
    } catch (error) {
      setState(() {
        _fileError = 'No se pudo seleccionar el archivo: $error';
      });
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();

    final formIsValid = _formKey.currentState!.validate();

    if (_selectedFile == null || _selectedFile!.bytes == null) {
      setState(() {
        _fileError = 'Debe adjuntar un documento PDF.';
      });
    }

    if (!formIsValid ||
        _selectedFile == null ||
        _selectedFile!.bytes == null) {
      return;
    }

    setState(() {
      _saving = true;
      _fileError = null;
    });

    String? uploadedPath;

    try {
      final file = _selectedFile!;
      final bytes = file.bytes as Uint8List;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final safeName = _sanitizeFileName(file.name);
      final movementFolder =
          widget.isEntry ? 'entradas' : 'salidas';

      uploadedPath =
          '${widget.product['id']}/$movementFolder/${timestamp}_$safeName';

      await widget.client.storage
          .from(widget.bucketName)
          .uploadBinary(
            uploadedPath,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'application/pdf',
              upsert: false,
            ),
          );

      await widget.client.rpc(
        'register_stock_movement',
        params: {
          'p_product_id': widget.product['id'],
          'p_movement_type':
              widget.isEntry ? 'ENTRY' : 'EXIT',
          'p_quantity':
              int.parse(_quantityController.text.trim()),
          'p_reason': _reasonController.text.trim(),
          'p_reference':
              _referenceController.text.trim().isEmpty
                  ? null
                  : _referenceController.text.trim(),
          'p_document_type': _documentType,
          'p_document_number':
              _documentNumberController.text.trim(),
          'p_person_or_company': _personController.text.trim(),
          'p_document_url': uploadedPath,
          'p_document_name': file.name,
        },
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } on StorageException catch (error) {
      if (uploadedPath != null) {
        await _tryDeleteUploadedFile(uploadedPath);
      }

      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      _showError(error.message);
    } on PostgrestException catch (error) {
      if (uploadedPath != null) {
        await _tryDeleteUploadedFile(uploadedPath);
      }

      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      _showError(error.message);
    } catch (error) {
      if (uploadedPath != null) {
        await _tryDeleteUploadedFile(uploadedPath);
      }

      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      _showError('No se pudo registrar el movimiento: $error');
    }
  }

  Future<void> _tryDeleteUploadedFile(String path) async {
    try {
      await widget.client.storage
          .from(widget.bucketName)
          .remove([path]);
    } catch (_) {
      // Si la limpieza falla, no se oculta el error principal.
    }
  }

  String _sanitizeFileName(String name) {
    return name
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Widget _buildDocumentPicker() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final file = _selectedFile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Documento PDF *',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _saving ? null : _pickPdf,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: file == null
                  ? colors.surfaceContainerLowest
                  : colors.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _fileError != null
                    ? colors.error
                    : file == null
                        ? colors.outlineVariant
                        : colors.secondary,
              ),
            ),
            child: file == null
                ? Row(
                    children: [
                      Icon(
                        Icons.upload_file_rounded,
                        color: colors.primary,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Seleccionar documento',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Solo PDF · Máximo 5 MB',
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  )
                : Row(
                    children: [
                      Icon(
                        Icons.picture_as_pdf_rounded,
                        color: colors.onSecondaryContainer,
                        size: 36,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${(file.size / 1024).toStringAsFixed(1)} KB · PDF listo',
                              style: TextStyle(
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.check_circle_rounded,
                        color: colors.onSecondaryContainer,
                      ),
                    ],
                  ),
          ),
        ),
        if (_fileError != null) ...[
          const SizedBox(height: 6),
          Text(
            _fileError!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.error,
            ),
          ),
        ],
        if (file != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _pickPdf,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Cambiar PDF'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Quitar archivo',
                onPressed: _saving
                    ? null
                    : () {
                        setState(() {
                          _selectedFile = null;
                          _fileError = null;
                        });
                      },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEntry = widget.isEntry;

    return DraggableScrollableSheet(
      initialChildSize: 0.94,
      minChildSize: 0.72,
      maxChildSize: 0.98,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: isEntry
                          ? colors.primaryContainer
                          : colors.errorContainer,
                      child: Icon(
                        isEntry
                            ? Icons.add_rounded
                            : Icons.remove_rounded,
                        color: isEntry
                            ? colors.onPrimaryContainer
                            : colors.onErrorContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEntry
                                ? 'Registrar entrada'
                                : 'Registrar salida',
                            style:
                                theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.product['name']?.toString() ??
                                'Producto',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed:
                          _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    controller: scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      20,
                      18,
                      20,
                      24 + MediaQuery.of(context).viewInsets.bottom,
                    ),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colors.outlineVariant,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Stock actual',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            Text(
                              '$_currentStock unidades',
                              style:
                                  theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _quantityController,
                        enabled: !_saving,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Cantidad *',
                          hint: 'Ingrese la cantidad',
                          icon: Icons.numbers_rounded,
                        ),
                        validator: (value) {
                          final quantity =
                              int.tryParse(value?.trim() ?? '');

                          if (quantity == null || quantity <= 0) {
                            return 'Ingrese una cantidad mayor que cero.';
                          }

                          if (!isEntry && quantity > _currentStock) {
                            return 'Stock insuficiente.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _reasonController,
                        enabled: !_saving,
                        textCapitalization:
                            TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Motivo *',
                          hint: isEntry
                              ? 'Ej. Compra de mercadería'
                              : 'Ej. Venta, daño o vencimiento',
                          icon: Icons.description_outlined,
                        ),
                        validator: (value) {
                          if (value == null ||
                              value.trim().isEmpty) {
                            return 'Ingrese el motivo del movimiento.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _personController,
                        enabled: !_saving,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Persona o empresa *',
                          hint: isEntry
                              ? 'Proveedor o empresa vendedora'
                              : 'Cliente, persona o empresa',
                          icon: Icons.business_outlined,
                        ),
                        validator: (value) {
                          if (value == null ||
                              value.trim().isEmpty) {
                            return 'Ingrese la persona o empresa.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _documentType,
                        isExpanded: true,
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Tipo de documento *',
                          icon: Icons.receipt_long_outlined,
                        ),
                        items: widget.documentTypes
                            .map(
                              (type) => DropdownMenuItem<String>(
                                value: type,
                                child: Text(type),
                              ),
                            )
                            .toList(),
                        onChanged: _saving
                            ? null
                            : (value) {
                                setState(() {
                                  _documentType = value;
                                });
                              },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Seleccione un tipo de documento.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _documentNumberController,
                        enabled: !_saving,
                        textInputAction: TextInputAction.next,
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Número del documento *',
                          hint: 'Ej. 001-001-000123456',
                          icon: Icons.tag_rounded,
                        ),
                        validator: (value) {
                          if (value == null ||
                              value.trim().isEmpty) {
                            return 'Ingrese el número del documento.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      _buildDocumentPicker(),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _referenceController,
                        enabled: !_saving,
                        textCapitalization:
                            TextCapitalization.sentences,
                        minLines: 2,
                        maxLines: 3,
                        decoration: widget.fieldDecoration(
                          context: context,
                          label: 'Referencia adicional',
                          hint: 'Lote, observación u otro dato opcional',
                          icon: Icons.notes_rounded,
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  isEntry
                                      ? Icons.add_circle_outline
                                      : Icons
                                          .remove_circle_outline,
                                ),
                          label: Text(
                            _saving
                                ? 'Guardando movimiento...'
                                : isEntry
                                    ? 'Registrar entrada'
                                    : 'Registrar salida',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HistorySheet extends StatelessWidget {
  const _HistorySheet({
    required this.client,
    required this.bucketName,
    required this.product,
    required this.movements,
  });

  final SupabaseClient client;
  final String bucketName;
  final Map<String, dynamic> product;
  final List<Map<String, dynamic>> movements;

  Future<void> _openDocument(
    BuildContext context,
    Map<String, dynamic> movement,
  ) async {
    final path = movement['document_url']?.toString().trim() ?? '';

    if (path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Este movimiento no tiene un documento adjunto.',
          ),
        ),
      );
      return;
    }

    try {
      final signedUrl = await client.storage
          .from(bucketName)
          .createSignedUrl(path, 60 * 10);

      final uri = Uri.parse(signedUrl);

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo abrir el documento.'),
          ),
        );
      }
    } on StorageException catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el documento: $error'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  String _formatDate(dynamic value) {
    if (value == null) return 'Fecha no disponible';

    final date = DateTime.tryParse(value.toString())?.toLocal();

    if (date == null) return value.toString();

    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];

    final day = date.day.toString().padLeft(2, '0');
    final month = months[date.month - 1];
    final year = date.year;
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day $month $year · $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.90,
      minChildSize: 0.55,
      maxChildSize: 0.98,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: colors.primaryContainer,
                      child: Icon(
                        Icons.history_rounded,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Historial de movimientos',
                            style:
                                theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            product['name']?.toString() ?? 'Producto',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: movements.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.history_toggle_off_rounded,
                                size: 58,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'No hay movimientos registrados.',
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding:
                            const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        itemCount: movements.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final movement = movements[index];
                          final isEntry =
                              movement['movement_type'] == 'ENTRY';
                          final documentPath =
                              movement['document_url']
                                      ?.toString()
                                      .trim() ??
                                  '';
                          final documentType =
                              movement['document_type']
                                      ?.toString()
                                      .trim() ??
                                  '';
                          final documentNumber =
                              movement['document_number']
                                      ?.toString()
                                      .trim() ??
                                  '';
                          final person =
                              movement['person_or_company']
                                      ?.toString()
                                      .trim() ??
                                  '';
                          final reason =
                              movement['reason']
                                      ?.toString()
                                      .trim() ??
                                  '';
                          final reference =
                              movement['reference']
                                      ?.toString()
                                      .trim() ??
                                  '';

                          return Card(
                            elevation: 0,
                            color: colors.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(18),
                              side: BorderSide(
                                color: colors.outlineVariant,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: isEntry
                                            ? colors.primaryContainer
                                            : colors.errorContainer,
                                        child: Icon(
                                          isEntry
                                              ? Icons
                                                  .south_west_rounded
                                              : Icons
                                                  .north_east_rounded,
                                          color: isEntry
                                              ? colors
                                                  .onPrimaryContainer
                                              : colors
                                                  .onErrorContainer,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${isEntry ? 'Entrada +' : 'Salida -'}${movement['quantity']}',
                                              style: theme
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                fontWeight:
                                                    FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              _formatDate(
                                                movement['created_at'],
                                              ),
                                              style: theme
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                color: colors
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _InfoChip(
                                        icon: isEntry
                                            ? Icons.add_rounded
                                            : Icons.remove_rounded,
                                        label: isEntry
                                            ? 'Entrada'
                                            : 'Salida',
                                        backgroundColor: isEntry
                                            ? colors.primaryContainer
                                            : colors.errorContainer,
                                        foregroundColor: isEntry
                                            ? colors
                                                .onPrimaryContainer
                                            : colors
                                                .onErrorContainer,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: colors
                                          .surfaceContainerHighest,
                                      borderRadius:
                                          BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _HistoryValue(
                                            label: 'Stock anterior',
                                            value:
                                                '${movement['previous_stock']}',
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_forward_rounded,
                                          color: colors.primary,
                                        ),
                                        Expanded(
                                          child: _HistoryValue(
                                            label: 'Nuevo stock',
                                            value:
                                                '${movement['new_stock']}',
                                            alignEnd: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (reason.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    _DetailRow(
                                      icon: Icons
                                          .description_outlined,
                                      label: 'Motivo',
                                      value: reason,
                                    ),
                                  ],
                                  if (person.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    _DetailRow(
                                      icon: Icons.business_outlined,
                                      label: 'Persona o empresa',
                                      value: person,
                                    ),
                                  ],
                                  if (documentType.isNotEmpty ||
                                      documentNumber.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    _DetailRow(
                                      icon:
                                          Icons.receipt_long_outlined,
                                      label: 'Documento',
                                      value: [
                                        documentType,
                                        documentNumber.isEmpty
                                            ? null
                                            : 'N.º $documentNumber',
                                      ]
                                          .whereType<String>()
                                          .where((item) =>
                                              item.isNotEmpty)
                                          .join(' · '),
                                    ),
                                  ],
                                  if (reference.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    _DetailRow(
                                      icon: Icons.notes_rounded,
                                      label: 'Referencia',
                                      value: reference,
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  if (documentPath.isNotEmpty)
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _openDocument(
                                        context,
                                        movement,
                                      ),
                                      icon: const Icon(
                                        Icons.picture_as_pdf_rounded,
                                      ),
                                      label: const Text(
                                        'Ver documento PDF',
                                      ),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: colors.errorContainer,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons
                                                .warning_amber_rounded,
                                            color: colors
                                                .onErrorContainer,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Movimiento antiguo sin documento adjunto.',
                                              style: TextStyle(
                                                color: colors
                                                    .onErrorContainer,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foregroundColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryValue extends StatelessWidget {
  const _HistoryValue({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 19,
          color: colors.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: Theme.of(context).textTheme.bodyMedium,
              children: [
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: value),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: colors.onErrorContainer,
              size: 42,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.onErrorContainer,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
