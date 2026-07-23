import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() =>
      _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState
    extends State<AdminCategoriesScreen> {
  final SupabaseClient _client = Supabase.instance.client;

  final TextEditingController _searchController =
      TextEditingController();

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _filteredCategories = [];

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    _loadCategories();
    _searchController.addListener(_filterCategories);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterCategories);
    _searchController.dispose();

    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _client
          .from('categories')
          .select(
            'id, name, description, is_active, created_at',
          )
          .order('name');

      final categories =
          List<Map<String, dynamic>>.from(response);

      if (!mounted) {
        return;
      }

      setState(() {
        _categories = categories;
        _filteredCategories = categories;
        _isLoading = false;
      });

      _filterCategories();
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage =
            'No se pudieron cargar las categorías: $error';

        _isLoading = false;
      });
    }
  }

  void _filterCategories() {
    final query =
        _searchController.text.trim().toLowerCase();

    setState(() {
      if (query.isEmpty) {
        _filteredCategories =
            List<Map<String, dynamic>>.from(
          _categories,
        );

        return;
      }

      _filteredCategories = _categories.where((category) {
        final name =
            category['name']?.toString().toLowerCase() ?? '';

        final description = category['description']
                ?.toString()
                .toLowerCase() ??
            '';

        return name.contains(query) ||
            description.contains(query);
      }).toList();
    });
  }

  Future<void> _openCategoryForm({
    Map<String, dynamic>? category,
  }) async {
    final isEditing = category != null;

    final nameController = TextEditingController(
      text: category?['name']?.toString() ?? '',
    );

    final descriptionController = TextEditingController(
      text: category?['description']?.toString() ?? '',
    );

    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> saveCategory() async {
              if (!formKey.currentState!.validate()) {
                return;
              }

              setDialogState(() {
                isSaving = true;
              });

              try {
                final name = nameController.text.trim();
                final description =
                    descriptionController.text.trim();

                final duplicateQuery = _client
                    .from('categories')
                    .select('id')
                    .ilike('name', name);

                final duplicateResponse =
                    await duplicateQuery;

                final duplicates =
                    List<Map<String, dynamic>>.from(
                  duplicateResponse,
                );

                final hasDuplicate = duplicates.any(
                  (item) =>
                      !isEditing ||
                      item['id'].toString() !=
                          category['id'].toString(),
                );

                if (hasDuplicate) {
                  if (!dialogContext.mounted) {
                    return;
                  }

                  setDialogState(() {
                    isSaving = false;
                  });

                  ScaffoldMessenger.of(this.context)
                      .showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Ya existe una categoría con ese nombre.',
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );

                  return;
                }

                final categoryData = {
                  'name': name,
                  'description':
                      description.isEmpty ? null : description,
                };

                if (isEditing) {
                  final updatedRows = await _client
                      .from('categories')
                      .update(categoryData)
                      .eq('id', category['id'])
                      .select('id');

                  if (updatedRows.isEmpty) {
                    throw Exception(
                      'Supabase no permitió actualizar la categoría.',
                    );
                  }
                } else {
                  final insertedRows = await _client
                      .from('categories')
                      .insert({
                        ...categoryData,
                        'is_active': true,
                      })
                      .select('id');

                  if (insertedRows.isEmpty) {
                    throw Exception(
                      'Supabase no permitió crear la categoría.',
                    );
                  }
                }

                if (!dialogContext.mounted) {
                  return;
                }

                Navigator.pop(dialogContext, true);
              } on PostgrestException catch (error) {
                if (!dialogContext.mounted) {
                  return;
                }

                setDialogState(() {
                  isSaving = false;
                });

                ScaffoldMessenger.of(this.context)
                    .showSnackBar(
                  SnackBar(
                    content: Text(
                      'Error de Supabase: ${error.message}',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
              } catch (error) {
                if (!dialogContext.mounted) {
                  return;
                }

                setDialogState(() {
                  isSaving = false;
                });

                ScaffoldMessenger.of(this.context)
                    .showSnackBar(
                  SnackBar(
                    content: Text(
                      'No se pudo guardar la categoría: $error',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }

            InputDecoration dialogFieldDecoration({
              required String label,
              required IconData icon,
              String? hint,
              bool alignLabelWithHint = false,
            }) {
              return InputDecoration(
                labelText: label,
                hintText: hint,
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

            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              title: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xffE8F7F2),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      isEditing
                          ? Icons.edit_outlined
                          : Icons.add_rounded,
                      color: const Color(0xff146C43),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing
                              ? 'Editar categoría'
                              : 'Nueva categoría',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isEditing
                              ? 'Actualiza la información de la categoría.'
                              : 'Registra una nueva categoría de medicamentos.',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.normal,
                            color: Color(0xff6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: nameController,
                          enabled: !isSaving,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          decoration: dialogFieldDecoration(
                            label: 'Nombre',
                            hint: 'Ejemplo: Analgésicos',
                            icon: Icons.category_outlined,
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Ingrese el nombre de la categoría.';
                            }

                            if (value.trim().length < 3) {
                              return 'El nombre debe tener al menos 3 caracteres.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: descriptionController,
                          enabled: !isSaving,
                          minLines: 3,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: dialogFieldDecoration(
                            label: 'Descripción',
                            hint: 'Descripción breve de la categoría',
                            icon: Icons.description_outlined,
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                OutlinedButton(
                  onPressed: isSaving
                      ? null
                      : () {
                          Navigator.pop(dialogContext, false);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xff374151),
                    side: const BorderSide(
                      color: Color(0xffCBD5D1),
                    ),
                    minimumSize: const Size(115, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: isSaving ? null : saveCategory,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xff146C43),
                    minimumSize: const Size(170, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          isEditing
                              ? Icons.save_outlined
                              : Icons.add_rounded,
                        ),
                  label: Text(
                    isSaving
                        ? 'Guardando...'
                        : isEditing
                            ? 'Guardar cambios'
                            : 'Crear categoría',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    descriptionController.dispose();

    if (saved == true) {
      await _loadCategories();

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Categoría actualizada correctamente.'
                : 'Categoría creada correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _toggleCategoryStatus(
    Map<String, dynamic> category,
  ) async {
    final categoryId = category['id'];
    final currentStatus = category['is_active'] == true;
    final newStatus = !currentStatus;

    final categoryName =
        category['name']?.toString() ?? 'Categoría';

    try {
      final updatedRows = await _client
          .from('categories')
          .update({
            'is_active': newStatus,
          })
          .eq('id', categoryId)
          .select('id, is_active');

      if (!mounted) {
        return;
      }

      if (updatedRows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Supabase no permitió cambiar el estado de la categoría.',
            ),
            backgroundColor: Colors.orange,
          ),
        );

        return;
      }

      await _loadCategories();

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus
                ? '$categoryName fue activada.'
                : '$categoryName fue desactivada.',
          ),
          backgroundColor: Colors.green,
        ),
      );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Gestión de categorías',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loadCategories,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          _openCategoryForm();
        },
        backgroundColor: const Color(0xff146C43),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Nueva categoría',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadCategories,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: 'Buscar categoría...',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: Color(0xff146C43),
                              ),
                              suffixIcon:
                                  _searchController.text.isNotEmpty
                                      ? IconButton(
                                          tooltip: 'Limpiar búsqueda',
                                          onPressed: () {
                                            _searchController.clear();
                                          },
                                          icon: const Icon(
                                            Icons.close_rounded,
                                          ),
                                        )
                                      : null,
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding:
                                  const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 18,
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
                          const SizedBox(height: 18),
                          if (_isLoading)
                            const Padding(
                              padding: EdgeInsets.only(top: 80),
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (_errorMessage != null)
                            _CategoryErrorView(
                              message: _errorMessage!,
                              onRetry: _loadCategories,
                            )
                          else if (_filteredCategories.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 80),
                              child: Center(
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.category_outlined,
                                      size: 64,
                                      color: Colors.grey,
                                    ),
                                    SizedBox(height: 12),
                                    Text(
                                      'No se encontraron categorías.',
                                      style: TextStyle(fontSize: 17),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else ...[
                            Text(
                              '${_filteredCategories.length} categorías registradas',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xff1F2937),
                                  ),
                            ),
                            const SizedBox(height: 14),
                            ..._filteredCategories.map((category) {
                              return _CategoryCard(
                                category: category,
                                onEdit: () {
                                  _openCategoryForm(
                                    category: category,
                                  );
                                },
                                onToggleStatus: () {
                                  _toggleCategoryStatus(category);
                                },
                              );
                            }),
                            const SizedBox(height: 90),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final Map<String, dynamic> category;
  final VoidCallback onEdit;
  final VoidCallback onToggleStatus;

  const _CategoryCard({
    required this.category,
    required this.onEdit,
    required this.onToggleStatus,
  });

  @override
  Widget build(BuildContext context) {
    final name =
        category['name']?.toString() ?? 'Sin nombre';

    final description =
        category['description']?.toString().trim() ?? '';

    final isActive = category['is_active'] == true;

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
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xffE8F7F2)
                    : const Color(0xffF3F4F6),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.category_outlined,
                color: isActive
                    ? const Color(0xff146C43)
                    : const Color(0xff6B7280),
                size: 34,
              ),
            ),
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
                      Chip(
                        backgroundColor: isActive
                            ? const Color(0xffE8F7F2)
                            : const Color(0xffFDECEC),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        avatar: Icon(
                          isActive
                              ? Icons.check_circle_outline
                              : Icons.cancel_outlined,
                          size: 18,
                          color: isActive
                              ? const Color(0xff146C43)
                              : const Color(0xffB42318),
                        ),
                        label: Text(
                          isActive ? 'Activa' : 'Inactiva',
                          style: TextStyle(
                            color: isActive
                                ? const Color(0xff146C43)
                                : const Color(0xffB42318),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      description,
                      style: const TextStyle(
                        color: Color(0xff4B5563),
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onEdit,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xff146C43),
                          side: const BorderSide(
                            color: Color(0xff146C43),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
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
                            borderRadius: BorderRadius.circular(14),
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

class _CategoryErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _CategoryErrorView({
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