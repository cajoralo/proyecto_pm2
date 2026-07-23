import 'dart:typed_data';

import 'package:excel/excel.dart' as excel;
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final SupabaseClient _client = Supabase.instance.client;

  late DateTime _startDate;
  late DateTime _endDate;

  bool _isLoading = true;
  bool _isExporting = false;
  String? _errorMessage;
  String _selectedPeriod = 'month';

  String? _selectedCustomerId;
  String? _selectedProductName;
  String _paymentMethod = 'ALL';
  String _saleStatus = 'ALL';
  String _chartType = 'DAILY';

  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _details = [];
  List<Map<String, dynamic>> _payments = [];
  final Map<String, Map<String, dynamic>> _customersById = {};

  @override
  void initState() {
    super.initState();
    _setCurrentMonth();
    _loadReports();
  }

  String? _key(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  double _toDouble(dynamic value) {
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _toInt(dynamic value) {
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  void _setToday() {
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _endDate = _startDate;
  }

  void _setCurrentWeek() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    _startDate = today.subtract(
      Duration(days: today.weekday - 1),
    );
    _endDate = today;
  }

  void _setCurrentMonth() {
    final now = DateTime.now();

    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month, now.day);
  }

  DateTime get _endExclusive =>
      DateTime(_endDate.year, _endDate.month, _endDate.day + 1);

  Future<void> _loadReports() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final salesResponse = await _client
          .from('sales')
          .select(
            'id, invoice_number, customer_id, subtotal, discount, tax, '
            'total, payment_method, status, created_at',
          )
          .gte('created_at', _startDate.toIso8601String())
          .lt('created_at', _endExclusive.toIso8601String())
          .order('created_at', ascending: true);

      final sales =
          List<Map<String, dynamic>>.from(salesResponse);

      final saleIds = sales
          .map((sale) => sale['id'])
          .where((id) => id != null)
          .toList();

      final customerIds = sales
          .map((sale) => sale['customer_id'])
          .where(
            (id) =>
                id != null && id.toString().trim().isNotEmpty,
          )
          .toSet()
          .toList();

      List<Map<String, dynamic>> details = [];
      List<Map<String, dynamic>> payments = [];
      final customers = <String, Map<String, dynamic>>{};

      if (saleIds.isNotEmpty) {
        final detailsResponse = await _client
            .from('sale_details')
            .select(
              'sale_id, product_id, product_name, quantity, '
              'unit_price, subtotal',
            )
            .inFilter('sale_id', saleIds);

        details =
            List<Map<String, dynamic>>.from(detailsResponse);

        final paymentsResponse = await _client
            .from('payments')
            .select(
              'sale_id, method, amount, status, created_at',
            )
            .inFilter('sale_id', saleIds)
            .order('created_at', ascending: false);

        payments =
            List<Map<String, dynamic>>.from(paymentsResponse);
      }

      if (customerIds.isNotEmpty) {
        final customersResponse = await _client
            .from('customers')
            .select(
              'id, identification, full_name, email, phone',
            )
            .inFilter('id', customerIds);

        for (final customer
            in List<Map<String, dynamic>>.from(
          customersResponse,
        )) {
          final id = _key(customer['id']);
          if (id != null) {
            customers[id] = customer;
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _sales = sales;
        _details = details;
        _payments = payments;

        _customersById
          ..clear()
          ..addAll(customers);

        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            'No se pudieron cargar los reportes: $error';
        _isLoading = false;
      });
    }
  }

  Future<void> _selectCustomRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: _startDate,
        end: _endDate,
      ),
      helpText: 'Seleccionar rango de fechas',
      cancelText: 'Cancelar',
      confirmText: 'Aplicar',
      saveText: 'Aplicar',
    );

    if (range == null || !mounted) return;

    setState(() {
      _selectedPeriod = 'custom';
      _startDate = range.start;
      _endDate = range.end;
    });

    await _loadReports();
  }

  Future<void> _changePeriod(String period) async {
    setState(() {
      _selectedPeriod = period;

      switch (period) {
        case 'today':
          _setToday();
          break;
        case 'week':
          _setCurrentWeek();
          break;
        case 'month':
          _setCurrentMonth();
          break;
      }
    });

    await _loadReports();
  }

  Map<String, Map<String, dynamic>> get _latestPaymentBySale {
    final result = <String, Map<String, dynamic>>{};

    for (final payment in _payments) {
      final saleId = _key(payment['sale_id']);

      if (saleId != null && !result.containsKey(saleId)) {
        result[saleId] = payment;
      }
    }

    return result;
  }

  List<Map<String, dynamic>> get _filteredSales {
    final latestPayments = _latestPaymentBySale;

    return _sales.where((sale) {
      final saleId = _key(sale['id']);
      final customerId = _key(sale['customer_id']);
      final payment =
          saleId == null ? null : latestPayments[saleId];

      final method =
          (payment?['method'] ?? sale['payment_method'])
              ?.toString()
              .toUpperCase();

      final status =
          sale['status']?.toString().toUpperCase();

      final matchesCustomer = _selectedCustomerId == null ||
          customerId == _selectedCustomerId;

      final matchesPayment = _paymentMethod == 'ALL' ||
          method == _paymentMethod;

      final matchesStatus =
          _saleStatus == 'ALL' || status == _saleStatus;

      bool matchesProduct = true;

      if (_selectedProductName != null && saleId != null) {
        matchesProduct = _details.any((detail) {
          return _key(detail['sale_id']) == saleId &&
              detail['product_name']
                      ?.toString()
                      .trim()
                      .toLowerCase() ==
                  _selectedProductName!
                      .trim()
                      .toLowerCase();
        });
      }

      return matchesCustomer &&
          matchesPayment &&
          matchesStatus &&
          matchesProduct;
    }).toList();
  }

  Set<String> get _filteredSaleIds {
    return _filteredSales
        .map((sale) => _key(sale['id']))
        .whereType<String>()
        .toSet();
  }

  List<Map<String, dynamic>> get _filteredDetails {
    final saleIds = _filteredSaleIds;

    return _details.where((detail) {
      final saleId = _key(detail['sale_id']);

      if (saleId == null || !saleIds.contains(saleId)) {
        return false;
      }

      if (_selectedProductName == null) return true;

      return detail['product_name']
              ?.toString()
              .trim()
              .toLowerCase() ==
          _selectedProductName!.trim().toLowerCase();
    }).toList();
  }

  List<Map<String, dynamic>> get _customerOptions {
    final entries = _customersById.entries.toList()
      ..sort((a, b) {
        final nameA =
            a.value['full_name']?.toString().toLowerCase() ??
                '';
        final nameB =
            b.value['full_name']?.toString().toLowerCase() ??
                '';

        return nameA.compareTo(nameB);
      });

    return entries
        .map(
          (entry) => {
            'id': entry.key,
            ...entry.value,
          },
        )
        .toList();
  }

  List<String> get _productOptions {
    final products = _details
        .map(
          (detail) =>
              detail['product_name']?.toString().trim() ?? '',
        )
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort(
        (a, b) =>
            a.toLowerCase().compareTo(b.toLowerCase()),
      );

    return products;
  }

  int get _activeFilterCount {
    var count = 0;

    if (_selectedCustomerId != null) count++;
    if (_selectedProductName != null) count++;
    if (_paymentMethod != 'ALL') count++;
    if (_saleStatus != 'ALL') count++;
    if (_chartType != 'DAILY') count++;

    return count;
  }

  double get _totalSales {
    return _filteredSales.fold<double>(
      0,
      (sum, sale) => sum + _toDouble(sale['total']),
    );
  }

  int get _productsSold {
    return _filteredDetails.fold<int>(
      0,
      (sum, detail) =>
          sum + _toInt(detail['quantity']),
    );
  }

  int get _uniqueCustomers {
    return _filteredSales
        .map((sale) => _key(sale['customer_id']))
        .whereType<String>()
        .toSet()
        .length;
  }

  List<_ChartItem> get _dailySales {
    final grouped = <DateTime, double>{};

    for (final sale in _filteredSales) {
      final parsed = DateTime.tryParse(
        sale['created_at']?.toString() ?? '',
      );

      if (parsed == null) continue;

      final local = parsed.toLocal();
      final date = DateTime(
        local.year,
        local.month,
        local.day,
      );

      grouped[date] =
          (grouped[date] ?? 0) + _toDouble(sale['total']);
    }

    final dates = grouped.keys.toList()..sort();

    return dates
        .map(
          (date) => _ChartItem(
            label: '${date.day}/${date.month}',
            value: grouped[date] ?? 0,
          ),
        )
        .toList();
  }

  List<_ChartItem> get _weeklySales {
    final grouped = <DateTime, double>{};

    for (final sale in _filteredSales) {
      final parsed = DateTime.tryParse(
        sale['created_at']?.toString() ?? '',
      );

      if (parsed == null) continue;

      final local = parsed.toLocal();
      final day = DateTime(
        local.year,
        local.month,
        local.day,
      );
      final weekStart = day.subtract(
        Duration(days: day.weekday - 1),
      );

      grouped[weekStart] =
          (grouped[weekStart] ?? 0) +
              _toDouble(sale['total']);
    }

    final dates = grouped.keys.toList()..sort();

    return dates
        .map(
          (date) => _ChartItem(
            label: '${date.day}/${date.month}',
            value: grouped[date] ?? 0,
          ),
        )
        .toList();
  }

  List<_ChartItem> get _monthlySales {
    final grouped = <DateTime, double>{};

    for (final sale in _filteredSales) {
      final parsed = DateTime.tryParse(
        sale['created_at']?.toString() ?? '',
      );

      if (parsed == null) continue;

      final local = parsed.toLocal();
      final month = DateTime(local.year, local.month);

      grouped[month] =
          (grouped[month] ?? 0) + _toDouble(sale['total']);
    }

    final dates = grouped.keys.toList()..sort();

    return dates
        .map(
          (date) => _ChartItem(
            label:
                '${_monthShortName(date.month)} ${date.year}',
            value: grouped[date] ?? 0,
          ),
        )
        .toList();
  }

  List<_ProductReportItem> get _topProducts {
    final grouped = <String, _ProductReportItem>{};

    for (final detail in _filteredDetails) {
      final name =
          detail['product_name']?.toString().trim() ??
              'Producto';

      final current = grouped[name] ??
          _ProductReportItem(
            name: name,
            quantity: 0,
            total: 0,
          );

      grouped[name] = _ProductReportItem(
        name: name,
        quantity:
            current.quantity + _toInt(detail['quantity']),
        total:
            current.total + _toDouble(detail['subtotal']),
      );
    }

    final items = grouped.values.toList()
      ..sort((a, b) => b.quantity.compareTo(a.quantity));

    return items.take(10).toList();
  }

  List<_PaymentReportItem> get _paymentMethods {
    final grouped = <String, _PaymentReportItem>{};
    final latestPayments = _latestPaymentBySale;

    for (final sale in _filteredSales) {
      final saleId = _key(sale['id']);
      final payment =
          saleId == null ? null : latestPayments[saleId];

      final method =
          (payment?['method'] ?? sale['payment_method'])
                  ?.toString()
                  .toUpperCase() ??
              'OTHER';

      final current = grouped[method] ??
          _PaymentReportItem(
            method: method,
            quantity: 0,
            total: 0,
          );

      grouped[method] = _PaymentReportItem(
        method: method,
        quantity: current.quantity + 1,
        total:
            current.total + _toDouble(sale['total']),
      );
    }

    final items = grouped.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return items;
  }

  List<_CustomerReportItem> get _topCustomers {
    final grouped = <String, _CustomerReportItem>{};

    for (final sale in _filteredSales) {
      final customerId = _key(sale['customer_id']);
      final customer = customerId == null
          ? null
          : _customersById[customerId];

      final name =
          customer?['full_name']?.toString().trim() ??
              'Cliente no registrado';

      final current = grouped[name] ??
          _CustomerReportItem(
            name: name,
            purchases: 0,
            total: 0,
          );

      grouped[name] = _CustomerReportItem(
        name: name,
        purchases: current.purchases + 1,
        total:
            current.total + _toDouble(sale['total']),
      );
    }

    final items = grouped.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return items.take(10).toList();
  }

  List<_ChartItem> get _selectedChartItems {
    switch (_chartType) {
      case 'WEEKLY':
        return _weeklySales;
      case 'MONTHLY':
        return _monthlySales;
      case 'PRODUCTS':
        return _topProducts
            .map(
              (item) => _ChartItem(
                label: item.name,
                value: item.quantity.toDouble(),
              ),
            )
            .toList();
      case 'PAYMENTS':
        return _paymentMethods
            .map(
              (item) => _ChartItem(
                label: _paymentMethodName(item.method),
                value: item.total,
              ),
            )
            .toList();
      case 'CUSTOMERS':
        return _topCustomers
            .map(
              (item) => _ChartItem(
                label: item.name,
                value: item.total,
              ),
            )
            .toList();
      case 'DAILY':
      default:
        return _dailySales;
    }
  }

  String get _selectedChartTitle {
    switch (_chartType) {
      case 'WEEKLY':
        return 'Ventas por semana';
      case 'MONTHLY':
        return 'Ventas por mes';
      case 'PRODUCTS':
        return 'Productos más vendidos';
      case 'PAYMENTS':
        return 'Ventas por método de pago';
      case 'CUSTOMERS':
        return 'Clientes con más compras';
      case 'DAILY':
      default:
        return 'Ventas por día';
    }
  }

  String get _selectedCustomerName {
    if (_selectedCustomerId == null) return '';

    return _customersById[_selectedCustomerId]?['full_name']
            ?.toString() ??
        'Cliente';
  }

  void _clearFilters() {
    setState(() {
      _selectedCustomerId = null;
      _selectedProductName = null;
      _paymentMethod = 'ALL';
      _saleStatus = 'ALL';
      _chartType = 'DAILY';
    });
  }

  Future<void> _showFilters() async {
    String? customerId = _selectedCustomerId;
    String? productName = _selectedProductName;
    String paymentMethod = _paymentMethod;
    String saleStatus = _saleStatus;
    String chartType = _chartType;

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
                  borderRadius: BorderRadius.circular(15),
                ),
              );
            }

            return DraggableScrollableSheet(
              initialChildSize: 0.90,
              minChildSize: 0.65,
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
                          borderRadius:
                              BorderRadius.circular(20),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          20,
                          14,
                          12,
                          12,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  colors.primaryContainer,
                              child: Icon(
                                Icons.tune_rounded,
                                color:
                                    colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Filtros del reporte',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      fontWeight:
                                          FontWeight.bold,
                                    ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  Navigator.pop(
                                sheetContext,
                                false,
                              ),
                              icon: const Icon(
                                Icons.close_rounded,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior
                                  .onDrag,
                          padding: const EdgeInsets.all(20),
                          children: [
                            DropdownButtonFormField<String?>(
                              value: customerId,
                              isExpanded: true,
                              decoration: decoration(
                                'Cliente',
                                Icons.person_search_outlined,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child:
                                      Text('Todos los clientes'),
                                ),
                                ..._customerOptions.map(
                                  (customer) =>
                                      DropdownMenuItem<String?>(
                                    value:
                                        customer['id']?.toString(),
                                    child: Text(
                                      customer['full_name']
                                              ?.toString() ??
                                          'Cliente',
                                      overflow:
                                          TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                setSheetState(
                                  () => customerId = value,
                                );
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String?>(
                              value: productName,
                              isExpanded: true,
                              decoration: decoration(
                                'Producto',
                                Icons.medication_outlined,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child:
                                      Text('Todos los productos'),
                                ),
                                ..._productOptions.map(
                                  (product) =>
                                      DropdownMenuItem<String?>(
                                    value: product,
                                    child: Text(
                                      product,
                                      overflow:
                                          TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                setSheetState(
                                  () => productName = value,
                                );
                              },
                            ),
                            const SizedBox(height: 14),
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
                                  child:
                                      Text('Todos los métodos'),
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
                                    () =>
                                        paymentMethod = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              value: saleStatus,
                              isExpanded: true,
                              decoration: decoration(
                                'Estado de venta',
                                Icons
                                    .fact_check_outlined,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'ALL',
                                  child:
                                      Text('Todas las ventas'),
                                ),
                                DropdownMenuItem(
                                  value: 'COMPLETED',
                                  child: Text('Completadas'),
                                ),
                                DropdownMenuItem(
                                  value: 'CANCELLED',
                                  child: Text('Canceladas'),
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
                              value: chartType,
                              isExpanded: true,
                              decoration: decoration(
                                'Tipo de gráfico',
                                Icons.bar_chart_rounded,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'DAILY',
                                  child:
                                      Text('Ventas por día'),
                                ),
                                DropdownMenuItem(
                                  value: 'WEEKLY',
                                  child:
                                      Text('Ventas por semana'),
                                ),
                                DropdownMenuItem(
                                  value: 'MONTHLY',
                                  child:
                                      Text('Ventas por mes'),
                                ),
                                DropdownMenuItem(
                                  value: 'PRODUCTS',
                                  child: Text(
                                    'Productos más vendidos',
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'PAYMENTS',
                                  child: Text(
                                    'Métodos de pago',
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'CUSTOMERS',
                                  child: Text(
                                    'Clientes con más compras',
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setSheetState(
                                    () => chartType = value,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              height: 54,
                              child: FilledButton.icon(
                                onPressed: () =>
                                    Navigator.pop(
                                  sheetContext,
                                  true,
                                ),
                                icon: const Icon(
                                  Icons.check_rounded,
                                ),
                                label:
                                    const Text('Aplicar filtros'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () {
                                setSheetState(() {
                                  customerId = null;
                                  productName = null;
                                  paymentMethod = 'ALL';
                                  saleStatus = 'ALL';
                                  chartType = 'DAILY';
                                });
                              },
                              icon: const Icon(
                                Icons
                                    .filter_alt_off_outlined,
                              ),
                              label: const Text(
                                'Restablecer filtros',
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
        _selectedCustomerId = customerId;
        _selectedProductName = productName;
        _paymentMethod = paymentMethod;
        _saleStatus = saleStatus;
        _chartType = chartType;
      });
    }
  }

  Future<Uint8List> _buildPdf() async {
    final document = pw.Document();

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) {
          return [
            pw.Text(
              'FarmaServices - Reporte de ventas',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Periodo: ${_formatDate(_startDate)} - '
              '${_formatDate(_endDate)}',
            ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              headers: const ['Indicador', 'Valor'],
              data: [
                [
                  'Ventas totales',
                  '\$${_totalSales.toStringAsFixed(2)}',
                ],
                [
                  'Número de ventas',
                  '${_filteredSales.length}',
                ],
                [
                  'Productos vendidos',
                  '$_productsSold',
                ],
                [
                  'Clientes únicos',
                  '$_uniqueCustomers',
                ],
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'Ventas',
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headers: const [
                'Factura',
                'Cliente',
                'Fecha',
                'Estado',
                'Total',
              ],
              data: _filteredSales.map((sale) {
                final customerId = _key(sale['customer_id']);
                final customer = customerId == null
                    ? null
                    : _customersById[customerId];

                return [
                  sale['invoice_number']?.toString() ?? '',
                  customer?['full_name']?.toString() ??
                      'No registrado',
                  _formatDateTime(sale['created_at']),
                  _saleStatusName(
                    sale['status']?.toString(),
                  ),
                  '\$${_toDouble(sale['total']).toStringAsFixed(2)}',
                ];
              }).toList(),
            ),
          ];
        },
      ),
    );

    return document.save();
  }

  Future<void> _exportPdf() async {
    setState(() => _isExporting = true);

    try {
      final bytes = await _buildPdf();

      await FileSaver.instance.saveFile(
        name:
            'reporte_ventas_${_fileDate(_startDate)}_${_fileDate(_endDate)}',
        bytes: bytes,
        ext: 'pdf',
        mimeType: MimeType.pdf,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reporte PDF guardado correctamente.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      _showExportError(error);
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _printPdf() async {
    setState(() => _isExporting = true);

    try {
      final bytes = await _buildPdf();

      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Reporte de ventas',
      );
    } catch (error) {
      _showExportError(error);
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _exportExcel() async {
    setState(() => _isExporting = true);

    try {
      final excelFile = excel.Excel.createExcel();
      final sheet = excelFile['Reporte de ventas'];

      sheet.appendRow([
        excel.TextCellValue(
          'FarmaServices - Reporte de ventas',
        ),
      ]);

      sheet.appendRow([
        excel.TextCellValue('Periodo'),
        excel.TextCellValue(
          '${_formatDate(_startDate)} - '
          '${_formatDate(_endDate)}',
        ),
      ]);

      sheet.appendRow([]);

      sheet.appendRow([
        excel.TextCellValue('Indicador'),
        excel.TextCellValue('Valor'),
      ]);

      sheet.appendRow([
        excel.TextCellValue('Ventas totales'),
        excel.DoubleCellValue(_totalSales),
      ]);

      sheet.appendRow([
        excel.TextCellValue('Número de ventas'),
        excel.IntCellValue(_filteredSales.length),
      ]);

      sheet.appendRow([
        excel.TextCellValue('Productos vendidos'),
        excel.IntCellValue(_productsSold),
      ]);

      sheet.appendRow([
        excel.TextCellValue('Clientes únicos'),
        excel.IntCellValue(_uniqueCustomers),
      ]);

      sheet.appendRow([]);

      sheet.appendRow([
        excel.TextCellValue('Factura'),
        excel.TextCellValue('Cliente'),
        excel.TextCellValue('Fecha'),
        excel.TextCellValue('Estado'),
        excel.TextCellValue('Total'),
      ]);

      for (final sale in _filteredSales) {
        final customerId = _key(sale['customer_id']);

        final customer = customerId == null
            ? null
            : _customersById[customerId];

        sheet.appendRow([
          excel.TextCellValue(
            sale['invoice_number']?.toString() ?? '',
          ),
          excel.TextCellValue(
            customer?['full_name']?.toString() ??
                'No registrado',
          ),
          excel.TextCellValue(
            _formatDateTime(sale['created_at']),
          ),
          excel.TextCellValue(
            _saleStatusName(
              sale['status']?.toString(),
            ),
          ),
          excel.DoubleCellValue(
            _toDouble(sale['total']),
          ),
        ]);
      }

      final encoded = excelFile.encode();

      if (encoded == null) {
        throw Exception(
          'No se pudo generar el archivo Excel.',
        );
      }

      await FileSaver.instance.saveFile(
        name:
            'reporte_ventas_${_fileDate(_startDate)}_${_fileDate(_endDate)}',
        bytes: Uint8List.fromList(encoded),
        ext: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Reporte Excel guardado correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      _showExportError(error);
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  void _showExportError(Object error) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No se pudo exportar el reporte: $error'),
        backgroundColor:
            Theme.of(context).colorScheme.error,
      ),
    );
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  String _formatDateTime(dynamic value) {
    final parsed =
        DateTime.tryParse(value?.toString() ?? '');

    if (parsed == null) return 'Fecha no disponible';

    final local = parsed.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute =
        local.minute.toString().padLeft(2, '0');

    return '$day/$month/${local.year} $hour:$minute';
  }

  String _fileDate(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');

    return '${value.year}$month$day';
  }

  String _monthShortName(int month) {
    const names = [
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

    return names[month - 1];
  }

  String _paymentMethodName(String method) {
    switch (method.toUpperCase()) {
      case 'CARD':
        return 'Tarjeta';
      case 'TRANSFER':
        return 'Transferencia';
      case 'CASH':
        return 'Efectivo';
      default:
        return 'Otro';
    }
  }

  IconData _paymentMethodIcon(String method) {
    switch (method.toUpperCase()) {
      case 'CARD':
        return Icons.credit_card_outlined;
      case 'TRANSFER':
        return Icons.account_balance_outlined;
      case 'CASH':
        return Icons.payments_outlined;
      default:
        return Icons.payment_outlined;
    }
  }

  String _saleStatusName(String? status) {
    switch (status?.toUpperCase()) {
      case 'COMPLETED':
        return 'Completada';
      case 'CANCELLED':
        return 'Cancelada';
      default:
        return 'No registrado';
    }
  }

  Widget _buildDateFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('Hoy'),
          selected: _selectedPeriod == 'today',
          onSelected: (_) => _changePeriod('today'),
        ),
        ChoiceChip(
          label: const Text('Esta semana'),
          selected: _selectedPeriod == 'week',
          onSelected: (_) => _changePeriod('week'),
        ),
        ChoiceChip(
          label: const Text('Este mes'),
          selected: _selectedPeriod == 'month',
          onSelected: (_) => _changePeriod('month'),
        ),
        ActionChip(
          avatar: const Icon(
            Icons.date_range_outlined,
            size: 18,
          ),
          label: const Text('Rango personalizado'),
          onPressed: _selectCustomRange,
        ),
      ],
    );
  }

  Widget _buildSelectedRangeAndFilters() {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(
          color: Color(0xffE3ECE8),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Desde ${_formatDate(_startDate)} '
                    'hasta ${_formatDate(_endDate)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 430;

                final filterButton = FilledButton.tonalIcon(
                  onPressed: _showFilters,
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(
                    _activeFilterCount == 0
                        ? 'Más filtros'
                        : 'Filtros ($_activeFilterCount)',
                  ),
                );

                final clearButton = OutlinedButton.icon(
                  onPressed:
                      _activeFilterCount == 0 ? null : _clearFilters,
                  icon: const Icon(
                    Icons.filter_alt_off_outlined,
                  ),
                  label: const Text('Limpiar'),
                );

                if (narrow) {
                  return Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      filterButton,
                      const SizedBox(height: 8),
                      clearButton,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: filterButton),
                    const SizedBox(width: 10),
                    clearButton,
                  ],
                );
              },
            ),
            if (_activeFilterCount > 0) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (_selectedCustomerId != null)
                    InputChip(
                      avatar:
                          const Icon(Icons.person_outline),
                      label: Text(_selectedCustomerName),
                      onDeleted: () {
                        setState(() {
                          _selectedCustomerId = null;
                        });
                      },
                    ),
                  if (_selectedProductName != null)
                    InputChip(
                      avatar: const Icon(
                        Icons.medication_outlined,
                      ),
                      label: Text(_selectedProductName!),
                      onDeleted: () {
                        setState(() {
                          _selectedProductName = null;
                        });
                      },
                    ),
                  if (_paymentMethod != 'ALL')
                    InputChip(
                      avatar:
                          const Icon(Icons.payments_outlined),
                      label: Text(
                        _paymentMethodName(_paymentMethod),
                      ),
                      onDeleted: () {
                        setState(() {
                          _paymentMethod = 'ALL';
                        });
                      },
                    ),
                  if (_saleStatus != 'ALL')
                    InputChip(
                      avatar: const Icon(
                        Icons.fact_check_outlined,
                      ),
                      label: Text(
                        _saleStatusName(_saleStatus),
                      ),
                      onDeleted: () {
                        setState(() {
                          _saleStatus = 'ALL';
                        });
                      },
                    ),
                  if (_chartType != 'DAILY')
                    InputChip(
                      avatar:
                          const Icon(Icons.bar_chart_rounded),
                      label: Text(_selectedChartTitle),
                      onDeleted: () {
                        setState(() {
                          _chartType = 'DAILY';
                        });
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCards() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth >= 800
            ? (constraints.maxWidth - 36) / 4
            : constraints.maxWidth >= 500
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: cardWidth,
              child: _SummaryCard(
                title: 'Ventas totales',
                value: '\$${_totalSales.toStringAsFixed(2)}',
                icon: Icons.attach_money_outlined,
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _SummaryCard(
                title: 'Número de ventas',
                value: '${_filteredSales.length}',
                icon: Icons.receipt_long_outlined,
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _SummaryCard(
                title: 'Productos vendidos',
                value: '$_productsSold',
                icon: Icons.medication_outlined,
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _SummaryCard(
                title: 'Clientes únicos',
                value: '$_uniqueCustomers',
                icon: Icons.people_outline,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildChartSection() {
    final items = _selectedChartItems;

    return _ReportSection(
      title: _selectedChartTitle,
      icon: Icons.bar_chart_rounded,
      child: items.isEmpty
          ? const _EmptyReportMessage(
              message:
                  'No hay información para los filtros seleccionados.',
            )
          : SizedBox(
              height: 280,
              child: _ResponsiveBarChart(items: items),
            ),
    );
  }

  Widget _buildTopProductsSection() {
    final products = _topProducts;

    return _ReportSection(
      title: 'Productos más vendidos',
      icon: Icons.emoji_events_outlined,
      child: products.isEmpty
          ? const _EmptyReportMessage(
              message:
                  'No hay productos vendidos en este periodo.',
            )
          : Column(
              children: List.generate(
                products.length,
                (index) {
                  final product = products[index];

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Text('${index + 1}'),
                    ),
                    title: Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${product.quantity} unidades vendidas',
                    ),
                    trailing: Text(
                      '\$${product.total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _buildPaymentMethodsSection() {
    final payments = _paymentMethods;

    return _ReportSection(
      title: 'Métodos de pago',
      icon: Icons.payment_outlined,
      child: payments.isEmpty
          ? const _EmptyReportMessage(
              message:
                  'No hay pagos registrados en este periodo.',
            )
          : Column(
              children: payments.map((payment) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Icon(
                      _paymentMethodIcon(payment.method),
                    ),
                  ),
                  title: Text(
                    _paymentMethodName(payment.method),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${payment.quantity} pagos',
                  ),
                  trailing: Text(
                    '\$${payment.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildCustomersSection() {
    final customers = _topCustomers;

    return _ReportSection(
      title: 'Clientes con más compras',
      icon: Icons.people_alt_outlined,
      child: customers.isEmpty
          ? const _EmptyReportMessage(
              message:
                  'No hay clientes para los filtros seleccionados.',
            )
          : Column(
              children: List.generate(
                customers.length,
                (index) {
                  final customer = customers[index];

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Text('${index + 1}'),
                    ),
                    title: Text(
                      customer.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${customer.purchases} compras',
                    ),
                    trailing: Text(
                      '\$${customer.total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.red.shade200,
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.error_outline,
            size: 45,
            color: Colors.red.shade700,
          ),
          const SizedBox(height: 12),
          const Text(
            'No se pudieron cargar los reportes',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? '',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _loadReports,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xfff4f6f8),
      appBar: AppBar(
        title: const Text('Reportes'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Exportar reporte',
            enabled: !_isLoading && !_isExporting,
            onSelected: (value) {
              switch (value) {
                case 'PDF':
                  _exportPdf();
                  break;
                case 'EXCEL':
                  _exportExcel();
                  break;
                case 'PRINT':
                  _printPdf();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'PDF',
                child: ListTile(
                  leading: Icon(Icons.picture_as_pdf_outlined),
                  title: Text('Exportar PDF'),
                ),
              ),
              PopupMenuItem(
                value: 'EXCEL',
                child: ListTile(
                  leading: Icon(Icons.table_chart_outlined),
                  title: Text('Exportar Excel'),
                ),
              ),
              PopupMenuItem(
                value: 'PRINT',
                child: ListTile(
                  leading: Icon(Icons.print_outlined),
                  title: Text('Imprimir'),
                ),
              ),
            ],
            icon: _isExporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.download_outlined),
          ),
          IconButton(
            onPressed: _isLoading ? null : _loadReports,
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadReports,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildDateFilters(),
            const SizedBox(height: 14),
            _buildSelectedRangeAndFilters(),
            const SizedBox(height: 18),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_errorMessage != null)
              _buildError()
            else ...[
              Text(
                '${_filteredSales.length} venta'
                '${_filteredSales.length == 1 ? '' : 's'} '
                'encontrada'
                '${_filteredSales.length == 1 ? '' : 's'}',
                style: TextStyle(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              _buildSummaryCards(),
              const SizedBox(height: 22),
              _buildChartSection(),
              const SizedBox(height: 22),
              _buildTopProductsSection(),
              const SizedBox(height: 22),
              _buildPaymentMethodsSection(),
              const SizedBox(height: 22),
              _buildCustomersSection(),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffE3ECE8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.05),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xffE8F7F2),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                icon,
                color: const Color(0xff146C43),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xff6B7280),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Color(0xff1F2937),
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
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffE3ECE8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.05),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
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
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            child,
          ],
        ),
      ),
    );
  }
}

class _EmptyReportMessage extends StatelessWidget {
  const _EmptyReportMessage({
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        vertical: 28,
        horizontal: 14,
      ),
      child: Column(
        children: [
          const Icon(
            Icons.bar_chart_outlined,
            size: 46,
            color: Colors.grey,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResponsiveBarChart extends StatelessWidget {
  const _ResponsiveBarChart({
    required this.items,
  });

  final List<_ChartItem> items;

  @override
  Widget build(BuildContext context) {
    double maximum = 0;

    for (final item in items) {
      if (item.value > maximum) maximum = item.value;
    }

    if (maximum <= 0) maximum = 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final chartWidth = items.length <= 5
            ? constraints.maxWidth
            : items.length * 86.0;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: chartWidth,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: items.map((item) {
                final barHeight =
                    (item.value / maximum) * 170;

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          item.value.toStringAsFixed(2),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xff374151),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 38,
                          height:
                              barHeight < 7 ? 7 : barHeight,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary,
                            borderRadius:
                                const BorderRadius.vertical(
                              top: Radius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 38,
                          child: Text(
                            item.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xff6B7280),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}

class _ChartItem {
  const _ChartItem({
    required this.label,
    required this.value,
  });

  final String label;
  final double value;
}

class _ProductReportItem {
  const _ProductReportItem({
    required this.name,
    required this.quantity,
    required this.total,
  });

  final String name;
  final int quantity;
  final double total;
}

class _PaymentReportItem {
  const _PaymentReportItem({
    required this.method,
    required this.quantity,
    required this.total,
  });

  final String method;
  final int quantity;
  final double total;
}

class _CustomerReportItem {
  const _CustomerReportItem({
    required this.name,
    required this.purchases,
    required this.total,
  });

  final String name;
  final int purchases;
  final double total;
}
