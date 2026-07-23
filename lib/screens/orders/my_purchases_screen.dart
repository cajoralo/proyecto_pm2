import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'invoice_detail_screen.dart';

class MyPurchasesScreen extends StatefulWidget {
  const MyPurchasesScreen({super.key});

  @override
  State<MyPurchasesScreen> createState() =>
      _MyPurchasesScreenState();
}

class _MyPurchasesScreenState
    extends State<MyPurchasesScreen> {
  late Future<List<Map<String, dynamic>>> _purchasesFuture;

  @override
  void initState() {
    super.initState();
    _purchasesFuture = _loadPurchases();
  }

  Future<List<Map<String, dynamic>>> _loadPurchases() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      throw Exception(
        'Debes iniciar sesión para consultar tus compras.',
      );
    }

    final email = user.email?.trim();

    if (email == null || email.isEmpty) {
      throw Exception(
        'No se encontró el correo del usuario.',
      );
    }

    final customer = await client
        .from('customers')
        .select('id')
        .eq('email', email)
        .maybeSingle();

    if (customer == null) {
      return [];
    }

    final customerId = customer['id'];

    final response = await client
        .from('sales')
        .select(
          'id, invoice_number, customer_id, seller_id, subtotal, discount, '
          'tax, total, payment_method, status, notes, created_at, updated_at',
        )
        .eq('customer_id', customerId)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  Future<void> _refresh() async {
    final future = _loadPurchases();

    setState(() {
      _purchasesFuture = future;
    });

    await future;
  }

  String _money(dynamic value) {
    final amount = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0;

    return '\$${amount.toStringAsFixed(2)}';
  }

  String _formatDate(dynamic value) {
    final date =
        DateTime.tryParse(value?.toString() ?? '')?.toLocal();

    if (date == null) {
      return 'Fecha no disponible';
    }

    String twoDigits(int number) =>
        number.toString().padLeft(2, '0');

    return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year} '
        '• ${twoDigits(date.hour)}:${twoDigits(date.minute)}';
  }

  String _statusLabel(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'COMPLETED':
        return 'Completada';
      case 'PAID':
        return 'Pagada';
      case 'PENDING':
        return 'Pendiente';
      case 'CANCELLED':
        return 'Cancelada';
      default:
        return value?.toString() ?? 'Sin estado';
    }
  }

  Color _statusColor(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'COMPLETED':
      case 'PAID':
        return const Color(0xff1B8A4B);
      case 'PENDING':
        return const Color(0xffC47A00);
      case 'CANCELLED':
        return const Color(0xffC43D3D);
      default:
        return const Color(0xff6B7280);
    }
  }

  String _paymentLabel(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'CARD':
        return 'Tarjeta';
      case 'TRANSFER':
        return 'Transferencia';
      case 'CASH':
        return 'Efectivo';
      default:
        return value?.toString() ?? 'No disponible';
    }
  }

  IconData _paymentIcon(dynamic value) {
    switch (value?.toString().toUpperCase()) {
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

  String _shortInvoice(
    String? invoiceNumber,
    dynamic saleId,
  ) {
    final invoice = invoiceNumber?.trim() ?? '';

    if (invoice.isNotEmpty) {
      final parts = invoice.split('-');

      if (parts.length > 1) {
        return 'Factura #${parts.last}';
      }

      if (invoice.length > 12) {
        return 'Factura #${invoice.substring(invoice.length - 6)}';
      }

      return invoice;
    }

    return 'Venta #$saleId';
  }

  Future<void> _openInvoice(
    Map<String, dynamic> purchase,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InvoiceDetailScreen(
          purchase: purchase,
        ),
      ),
    );
  }

  Widget _buildHeader(int count) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xff146C43),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Historial de compras',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  count == 1
                      ? '1 compra registrada'
                      : '$count compras registradas',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.84),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPurchaseCard(
    Map<String, dynamic> purchase,
  ) {
    final invoiceNumber =
        purchase['invoice_number']?.toString().trim();

    final displayInvoice = _shortInvoice(
      invoiceNumber,
      purchase['id'],
    );

    final statusColor =
        _statusColor(purchase['status']);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffE3EAE6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.045),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => _openInvoice(purchase),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xffE8F4ED),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.receipt_long_outlined,
                        color: Color(0xff146C43),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayInvoice,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xff1F2937),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatDate(
                              purchase['created_at'],
                            ),
                            style: const TextStyle(
                              color: Color(0xff6B7280),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.11),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statusLabel(purchase['status']),
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 520;

                    final totalBox = _PurchaseInfoBlock(
                      label: 'TOTAL',
                      value: _money(purchase['total']),
                      valueColor: const Color(0xff146C43),
                      emphasized: true,
                    );

                    final paymentBox = _PurchaseInfoBlock(
                      label: 'MÉTODO DE PAGO',
                      value: _paymentLabel(
                        purchase['payment_method'],
                      ),
                      icon: _paymentIcon(
                        purchase['payment_method'],
                      ),
                    );

                    if (!wide) {
                      return Column(
                        children: [
                          totalBox,
                          const SizedBox(height: 16),
                          paymentBox,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: totalBox),
                        const SizedBox(width: 18),
                        Expanded(child: paymentBox),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _openInvoice(purchase),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(
                      Icons.arrow_forward_rounded,
                    ),
                    label: const Text(
                      'Ver detalle',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildError(Object? error) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 90),
          const Icon(
            Icons.error_outline,
            size: 70,
            color: Colors.red,
          ),
          const SizedBox(height: 18),
          const Text(
            'No se pudieron cargar tus compras',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$error',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xff6B7280),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: FilledButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Intentar nuevamente'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          Container(
            width: 92,
            height: 92,
            margin: const EdgeInsets.symmetric(
              horizontal: 100,
            ),
            decoration: BoxDecoration(
              color: const Color(0xffE8F4ED),
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 46,
              color: Color(0xff146C43),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Todavía no tienes compras',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Cuando realices una compra, tu factura aparecerá aquí.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xff6B7280),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mis compras',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _purchasesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return _buildError(snapshot.error);
          }

          final purchases = snapshot.data ?? [];

          if (purchases.isEmpty) {
            return _buildEmpty();
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth =
                    constraints.maxWidth >= 900 ? 1100.0 : 760.0;

                return ListView(
                  physics:
                      const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    18,
                    16,
                    28,
                  ),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxWidth,
                        ),
                        child: Column(
                          children: [
                            _buildHeader(purchases.length),
                            const SizedBox(height: 18),
                            ...List.generate(
                              purchases.length,
                              (index) => Padding(
                                padding: EdgeInsets.only(
                                  bottom:
                                      index == purchases.length - 1
                                          ? 0
                                          : 16,
                                ),
                                child: _buildPurchaseCard(
                                  purchases[index],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _PurchaseInfoBlock extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;
  final bool emphasized;

  const _PurchaseInfoBlock({
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xffF8FAF9),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xff6B7280),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 21,
                  color: const Color(0xff146C43),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    color:
                        valueColor ?? const Color(0xff1F2937),
                    fontSize: emphasized ? 24 : 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
