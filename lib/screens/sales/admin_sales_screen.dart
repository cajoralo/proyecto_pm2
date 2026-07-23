import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminSalesScreen extends StatefulWidget {
  const AdminSalesScreen({super.key});

  @override
  State<AdminSalesScreen> createState() => _AdminSalesScreenState();
}

class _AdminSalesScreenState extends State<AdminSalesScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _sales = [];
  final Map<String, Map<String, dynamic>> _customersById = {};
  final Map<String, Map<String, dynamic>> _paymentsBySaleId = {};

  bool _isLoading = true;
  String? _errorMessage;
  DateTime? _selectedDate;
  String _paymentMethodFilter = 'ALL';
  String _paymentStatusFilter = 'ALL';
  String _saleStatusFilter = 'ALL';
  String _sortOption = 'NEWEST';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_refreshFilters);
    _loadSales();
  }

  @override
  void dispose() {
    _searchController.removeListener(_refreshFilters);
    _searchController.dispose();
    super.dispose();
  }

  void _refreshFilters() {
    if (mounted) setState(() {});
  }

  String? _key(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Future<void> _loadSales() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final salesResponse = await _client
          .from('sales')
          .select(
            'id, invoice_number, customer_id, subtotal, discount, tax, '
            'total, payment_method, status, notes, created_at',
          )
          .order('created_at', ascending: false);

      final sales = List<Map<String, dynamic>>.from(salesResponse);

      _customersById.clear();
      _paymentsBySaleId.clear();

      final customerIds = sales
          .map((sale) => sale['customer_id'])
          .where((id) => id != null && id.toString().trim().isNotEmpty)
          .toSet()
          .toList();

      final saleIds = sales
          .map((sale) => sale['id'])
          .where((id) => id != null && id.toString().trim().isNotEmpty)
          .toList();

      if (customerIds.isNotEmpty) {
        final customersResponse = await _client
            .from('customers')
            .select(
              'id, identification, full_name, email, phone, address',
            )
            .inFilter('id', customerIds);

        for (final customer
            in List<Map<String, dynamic>>.from(customersResponse)) {
          final id = _key(customer['id']);
          if (id != null) {
            _customersById[id] = customer;
          }
        }
      }

      if (saleIds.isNotEmpty) {
        final paymentsResponse = await _client
            .from('payments')
            .select(
              'id, sale_id, method, amount, status, '
              'transaction_reference, card_last_four, '
              'authorization_code, paid_at, created_at',
            )
            .inFilter('sale_id', saleIds)
            .order('created_at', ascending: false);

        for (final payment
            in List<Map<String, dynamic>>.from(paymentsResponse)) {
          final saleId = _key(payment['sale_id']);

          if (saleId != null &&
              !_paymentsBySaleId.containsKey(saleId)) {
            _paymentsBySaleId[saleId] = payment;
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _sales = sales;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'No se pudieron cargar las ventas: $error';
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredSales {
    final query = _searchController.text.trim().toLowerCase();

    final filtered = _sales.where((sale) {
      final customerId = _key(sale['customer_id']);
      final customer =
          customerId == null ? null : _customersById[customerId];
      final payment = _paymentsBySaleId[_key(sale['id'])];

      final invoice =
          sale['invoice_number']?.toString().toLowerCase() ?? '';
      final customerName =
          customer?['full_name']?.toString().toLowerCase() ?? '';
      final identification =
          customer?['identification']?.toString().toLowerCase() ?? '';
      final email = customer?['email']?.toString().toLowerCase() ?? '';
      final phone = customer?['phone']?.toString().toLowerCase() ?? '';

      final matchesSearch = query.isEmpty ||
          invoice.contains(query) ||
          customerName.contains(query) ||
          identification.contains(query) ||
          email.contains(query) ||
          phone.contains(query);

      bool matchesDate = true;
      if (_selectedDate != null) {
        final parsed =
            DateTime.tryParse(sale['created_at']?.toString() ?? '');
        if (parsed == null) {
          matchesDate = false;
        } else {
          final local = parsed.toLocal();
          matchesDate = local.year == _selectedDate!.year &&
              local.month == _selectedDate!.month &&
              local.day == _selectedDate!.day;
        }
      }

      final method =
          (payment?['method'] ?? sale['payment_method'])
              ?.toString()
              .toUpperCase();

      final paymentStatus =
          payment?['status']?.toString().toUpperCase();

      final saleStatus =
          sale['status']?.toString().toUpperCase();

      final matchesMethod =
          _paymentMethodFilter == 'ALL' ||
              method == _paymentMethodFilter;

      final matchesPaymentStatus =
          _paymentStatusFilter == 'ALL' ||
              paymentStatus == _paymentStatusFilter;

      final matchesSaleStatus =
          _saleStatusFilter == 'ALL' ||
              saleStatus == _saleStatusFilter;

      return matchesSearch &&
          matchesDate &&
          matchesMethod &&
          matchesPaymentStatus &&
          matchesSaleStatus;
    }).toList();

    filtered.sort((a, b) {
      final dateA =
          DateTime.tryParse(a['created_at']?.toString() ?? '') ??
              DateTime(2000);
      final dateB =
          DateTime.tryParse(b['created_at']?.toString() ?? '') ??
              DateTime(2000);
      final totalA =
          double.tryParse(a['total']?.toString() ?? '') ?? 0;
      final totalB =
          double.tryParse(b['total']?.toString() ?? '') ?? 0;

      switch (_sortOption) {
        case 'OLDEST':
          return dateA.compareTo(dateB);
        case 'HIGHEST':
          return totalB.compareTo(totalA);
        case 'LOWEST':
          return totalA.compareTo(totalB);
        case 'NEWEST':
        default:
          return dateB.compareTo(dateA);
      }
    });

    return filtered;
  }

  int get _activeFilterCount {
    var count = 0;
    if (_selectedDate != null) count++;
    if (_paymentMethodFilter != 'ALL') count++;
    if (_paymentStatusFilter != 'ALL') count++;
    if (_saleStatusFilter != 'ALL') count++;
    if (_sortOption != 'NEWEST') count++;
    return count;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();

    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Seleccionar fecha de compras',
      cancelText: 'Cancelar',
      confirmText: 'Aplicar',
      fieldLabelText: 'Fecha',
      fieldHintText: 'dd/mm/aaaa',
    );

    if (selected == null || !mounted) return;

    setState(() {
      _selectedDate = selected;
    });
  }

  void _clearAllFilters() {
    setState(() {
      _searchController.clear();
      _selectedDate = null;
      _paymentMethodFilter = 'ALL';
      _paymentStatusFilter = 'ALL';
      _saleStatusFilter = 'ALL';
      _sortOption = 'NEWEST';
    });
  }

  Future<void> _showFilters() async {
    String paymentMethod = _paymentMethodFilter;
    String paymentStatus = _paymentStatusFilter;
    String saleStatus = _saleStatusFilter;
    String sortOption = _sortOption;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final colors = Theme.of(context).colorScheme;

            InputDecoration decoration(
              String label,
              IconData icon,
            ) {
              return InputDecoration(
                labelText: label,
                prefixIcon: Icon(icon),
                filled: true,
                fillColor: colors.surfaceContainerLowest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              );
            }

            return DraggableScrollableSheet(
              initialChildSize: 0.78,
              minChildSize: 0.55,
              maxChildSize: 0.95,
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
                        padding:
                            const EdgeInsets.fromLTRB(20, 14, 12, 12),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: colors.primaryContainer,
                              child: Icon(
                                Icons.tune_rounded,
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Filtros de ventas',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  Navigator.pop(sheetContext, false),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(20),
                          children: [
                            DropdownButtonFormField<String>(
                              value: paymentMethod,
                              isExpanded: true,
                              decoration: decoration(
                                'Método de pago',
                                Icons.payments_outlined,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'ALL',
                                  child: Text('Todos los métodos'),
                                ),
                                DropdownMenuItem(
                                  value: 'CASH',
                                  child: Text('Efectivo'),
                                ),
                                DropdownMenuItem(
                                  value: 'CARD',
                                  child: Text('Tarjeta'),
                                ),
                                DropdownMenuItem(
                                  value: 'TRANSFER',
                                  child: Text('Transferencia'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setSheetState(
                                    () => paymentMethod = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              value: paymentStatus,
                              isExpanded: true,
                              decoration: decoration(
                                'Estado del pago',
                                Icons.verified_outlined,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'ALL',
                                  child: Text('Todos los estados'),
                                ),
                                DropdownMenuItem(
                                  value: 'PAID',
                                  child: Text('Pagado'),
                                ),
                                DropdownMenuItem(
                                  value: 'PENDING',
                                  child: Text('Pendiente'),
                                ),
                                DropdownMenuItem(
                                  value: 'REFUNDED',
                                  child: Text('Reembolsado'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setSheetState(
                                    () => paymentStatus = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              value: saleStatus,
                              isExpanded: true,
                              decoration: decoration(
                                'Estado de la venta',
                                Icons.receipt_long_outlined,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'ALL',
                                  child: Text('Todas las ventas'),
                                ),
                                DropdownMenuItem(
                                  value: 'COMPLETED',
                                  child: Text('Completada'),
                                ),
                                DropdownMenuItem(
                                  value: 'CANCELLED',
                                  child: Text('Cancelada'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setSheetState(
                                    () => saleStatus = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              value: sortOption,
                              isExpanded: true,
                              decoration: decoration(
                                'Ordenar resultados',
                                Icons.sort_rounded,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'NEWEST',
                                  child: Text('Más recientes'),
                                ),
                                DropdownMenuItem(
                                  value: 'OLDEST',
                                  child: Text('Más antiguas'),
                                ),
                                DropdownMenuItem(
                                  value: 'HIGHEST',
                                  child: Text('Mayor monto'),
                                ),
                                DropdownMenuItem(
                                  value: 'LOWEST',
                                  child: Text('Menor monto'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setSheetState(
                                    () => sortOption = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              height: 52,
                              child: FilledButton.icon(
                                onPressed: () =>
                                    Navigator.pop(sheetContext, true),
                                icon: const Icon(Icons.check_rounded),
                                label: const Text('Aplicar filtros'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () {
                                setSheetState(() {
                                  paymentMethod = 'ALL';
                                  paymentStatus = 'ALL';
                                  saleStatus = 'ALL';
                                  sortOption = 'NEWEST';
                                });
                              },
                              icon: const Icon(
                                Icons.filter_alt_off_outlined,
                              ),
                              label: const Text(
                                'Restablecer filtros de esta ventana',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );

    if (applied == true && mounted) {
      setState(() {
        _paymentMethodFilter = paymentMethod;
        _paymentStatusFilter = paymentStatus;
        _saleStatusFilter = saleStatus;
        _sortOption = sortOption;
      });
    }
  }

  Future<void> _showSaleDetails(Map<String, dynamic> sale) async {
    final saleId = sale['id'];
    if (saleId == null) return;

    try {
      final detailsResponse = await _client
          .from('sale_details')
          .select('product_name, quantity, unit_price, subtotal')
          .eq('sale_id', saleId)
          .order('id');

      if (!mounted) return;

      final details =
          List<Map<String, dynamic>>.from(detailsResponse);

      final customerId = _key(sale['customer_id']);
      final customer =
          customerId == null ? null : _customersById[customerId];

      final payment = _paymentsBySaleId[_key(sale['id'])];

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
            contentPadding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
            title: Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    sale['invoice_number']?.toString() ??
                        'Detalle de venta',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 620,
              height: 560,
              child: ListView(
                children: [
                  const _SectionTitle(
                    icon: Icons.person_outline,
                    title: 'Datos del cliente',
                  ),
                  _InfoRow(
                    label: 'Nombre',
                    value: _customerValue(
                      customer?['full_name'],
                      'No registrado',
                    ),
                  ),
                  _InfoRow(
                    label: 'Cédula',
                    value: _customerValue(
                      customer?['identification'],
                      'No registrada',
                    ),
                  ),
                  _InfoRow(
                    label: 'Correo',
                    value: _customerValue(
                      customer?['email'],
                      'No registrado',
                    ),
                  ),
                  _InfoRow(
                    label: 'Teléfono',
                    value: _customerValue(
                      customer?['phone'],
                      'No registrado',
                    ),
                  ),
                  const Divider(height: 28),
                  const _SectionTitle(
                    icon: Icons.shopping_bag_outlined,
                    title: 'Compra',
                  ),
                  _InfoRow(
                    label: 'Fecha',
                    value: _formatDateTime(sale['created_at']),
                  ),
                  _InfoRow(
                    label: 'Estado',
                    value: _saleStatusName(sale['status']),
                  ),
                  const Divider(height: 28),
                  const _SectionTitle(
                    icon: Icons.medication_outlined,
                    title: 'Productos',
                  ),
                  if (details.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: Text('No hay productos registrados.'),
                      ),
                    )
                  else
                    ...details.map(
                      (detail) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            detail['product_name']?.toString() ??
                                'Producto',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${_toInt(detail['quantity']) ?? 0} × '
                            '\$${_money(detail['unit_price'])}',
                          ),
                          trailing: Text(
                            '\$${_money(detail['subtotal'])}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const Divider(height: 28),
                  const _SectionTitle(
                    icon: Icons.payments_outlined,
                    title: 'Pago',
                  ),
                  _InfoRow(
                    label: 'Método',
                    value: _paymentMethodName(
                      payment?['method'] ?? sale['payment_method'],
                    ),
                  ),
                  _InfoRow(
                    label: 'Estado',
                    value: _paymentStatusName(payment?['status']),
                  ),
                  if (payment != null)
                    _InfoRow(
                      label: 'Monto',
                      value: '\$${_money(payment['amount'])}',
                    ),
                  const Divider(height: 28),
                  const _SectionTitle(
                    icon: Icons.calculate_outlined,
                    title: 'Totales',
                  ),
                  _InfoRow(
                    label: 'Subtotal',
                    value: '\$${_money(sale['subtotal'])}',
                  ),
                  _InfoRow(
                    label: 'Descuento',
                    value: '\$${_money(sale['discount'])}',
                  ),
                  _InfoRow(
                    label: 'Impuesto',
                    value: '\$${_money(sale['tax'])}',
                  ),
                  _InfoRow(
                    label: 'TOTAL',
                    value: '\$${_money(sale['total'])}',
                    bold: true,
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close),
                label: const Text('Cerrar'),
              ),
            ],
          );
        },
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el detalle: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  static String _customerValue(dynamic value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static int? _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  static String _money(dynamic value) {
    final number =
        double.tryParse(value?.toString() ?? '') ?? 0;

    return number.toStringAsFixed(2);
  }

  static String _formatDate(DateTime value) {
    String two(int number) => number.toString().padLeft(2, '0');

    return '${two(value.day)}/${two(value.month)}/${value.year}';
  }

  static String _formatDateTime(dynamic value) {
    final parsed =
        DateTime.tryParse(value?.toString() ?? '');

    if (parsed == null) return 'Fecha no disponible';

    final local = parsed.toLocal();

    String two(int number) =>
        number.toString().padLeft(2, '0');

    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String _paymentMethodName(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'CASH':
        return 'Efectivo';
      case 'CARD':
        return 'Tarjeta';
      case 'TRANSFER':
        return 'Transferencia';
      default:
        return 'No registrado';
    }
  }

  static String _paymentStatusName(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'PAID':
        return 'Pagado';
      case 'PENDING':
        return 'Pendiente';
      case 'REFUNDED':
        return 'Reembolsado';
      default:
        return 'No registrado';
    }
  }

  static String _saleStatusName(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'COMPLETED':
        return 'Completada';
      case 'CANCELLED':
        return 'Cancelada';
      default:
        return 'No registrado';
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleSales = _filteredSales;

    final total = visibleSales.fold<double>(
      0,
      (sum, sale) =>
          sum +
          (double.tryParse(
                sale['total']?.toString() ?? '',
              ) ??
              0),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas de clientes'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loadSales,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSales,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Historial de compras',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Consulta las ventas realizadas y revisa los datos de cada cliente.',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Buscar venta',
                hintText: 'Factura, cliente, cédula, correo o teléfono',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: _searchController.clear,
                        icon: const Icon(Icons.close_rounded),
                      ),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 520;

                    final dateButton = OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text(
                        _selectedDate == null
                            ? 'Todas las fechas'
                            : _formatDate(_selectedDate!),
                      ),
                    );

                    final filtersButton = FilledButton.tonalIcon(
                      onPressed: _showFilters,
                      icon: const Icon(Icons.tune_rounded),
                      label: Text(
                        _activeFilterCount == 0
                            ? 'Más filtros'
                            : 'Filtros (${_activeFilterCount})',
                      ),
                    );

                    final clearButton = IconButton.outlined(
                      tooltip: 'Limpiar todos los filtros',
                      onPressed: _searchController.text.isEmpty &&
                              _activeFilterCount == 0
                          ? null
                          : _clearAllFilters,
                      icon: const Icon(
                        Icons.filter_alt_off_outlined,
                      ),
                    );

                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          dateButton,
                          const SizedBox(height: 10),
                          filtersButton,
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _searchController.text.isEmpty &&
                                    _activeFilterCount == 0
                                ? null
                                : _clearAllFilters,
                            icon: const Icon(
                              Icons.filter_alt_off_outlined,
                            ),
                            label: const Text('Limpiar filtros'),
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: dateButton),
                        const SizedBox(width: 10),
                        filtersButton,
                        const SizedBox(width: 8),
                        clearButton,
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${visibleSales.length} resultado${visibleSales.length == 1 ? '' : 's'} encontrados',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    icon: Icons.receipt_long_outlined,
                    label: 'Compras',
                    value: '${visibleSales.length}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryCard(
                    icon: Icons.payments_outlined,
                    label: 'Total vendido',
                    value: '\$${total.toStringAsFixed(2)}',
                  ),
                ),
              ],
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
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Column(
                    children: [
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadSales,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else if (visibleSales.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 70),
                child: Center(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.event_busy_outlined,
                        size: 58,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _searchController.text.isEmpty &&
                                _activeFilterCount == 0
                            ? 'No hay compras registradas.'
                            : 'No hay ventas que coincidan con los filtros.',
                        style: const TextStyle(fontSize: 17),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...visibleSales.map((sale) {
                final customerId = _key(sale['customer_id']);
                final customer = customerId == null
                    ? null
                    : _customersById[customerId];

                final payment =
                    _paymentsBySaleId[_key(sale['id'])];

                final customerName = _customerValue(
                  customer?['full_name'],
                  'Cliente sin nombre',
                );
                final identification = _customerValue(
                  customer?['identification'],
                  'Sin cédula',
                );
                final email = _customerValue(
                  customer?['email'],
                  'Sin correo',
                );

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _showSaleDetails(sale),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Icon(
                              Icons.shopping_bag_outlined,
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sale['invoice_number']
                                          ?.toString() ??
                                      'Factura sin número',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person_outline,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        customerName,
                                        style: const TextStyle(
                                          fontWeight:
                                              FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$identification · $email',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _formatDateTime(
                                    sale['created_at'],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Chip(
                                      visualDensity:
                                          VisualDensity.compact,
                                      avatar: const Icon(
                                        Icons.payments_outlined,
                                        size: 17,
                                      ),
                                      label: Text(
                                        _paymentMethodName(
                                          payment?['method'] ??
                                              sale[
                                                  'payment_method'],
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      visualDensity:
                                          VisualDensity.compact,
                                      avatar: const Icon(
                                        Icons.check_circle_outline,
                                        size: 17,
                                      ),
                                      label: Text(
                                        _paymentStatusName(
                                          payment?['status'],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.end,
                            children: [
                              Text(
                                '\$${_money(sale['total'])}',
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Icon(
                                Icons.chevron_right,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Icon(
              icon,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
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
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionTitle({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _InfoRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: bold ? 17 : 14,
                fontWeight:
                    bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
