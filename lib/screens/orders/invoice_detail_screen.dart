
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class InvoiceDetailScreen extends StatefulWidget {
  final Map<String, dynamic> purchase;

  const InvoiceDetailScreen({
    super.key,
    required this.purchase,
  });

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  late Future<_InvoiceData> _invoiceFuture;
  bool _isGeneratingPdf = false;

  @override
  void initState() {
    super.initState();
    _invoiceFuture = _loadInvoice();
  }

  Future<_InvoiceData> _loadInvoice() async {
    final client = Supabase.instance.client;
    final saleId = widget.purchase['id'];

    if (saleId == null) {
      throw Exception('No se encontró el identificador de la venta.');
    }

    final detailsResponse = await client
        .from('sale_details')
        .select(
          'id, sale_id, product_id, product_name, quantity, '
          'unit_price, subtotal, created_at',
        )
        .eq('sale_id', saleId)
        .order('id', ascending: true);

    Map<String, dynamic>? customer;

    final customerId = widget.purchase['customer_id'];

    if (customerId != null) {
      customer = await client
          .from('customers')
          .select()
          .eq('id', customerId)
          .maybeSingle();
    }

    return _InvoiceData(
      sale: widget.purchase,
      details: List<Map<String, dynamic>>.from(detailsResponse),
      customer: customer,
    );
  }

  Future<void> _refresh() async {
    final future = _loadInvoice();

    setState(() {
      _invoiceFuture = future;
    });

    await future;
  }

  double _number(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _money(dynamic value) {
    return '\$${_number(value).toStringAsFixed(2)}';
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();

    if (date == null) {
      return 'Fecha no disponible';
    }

    String twoDigits(int number) => number.toString().padLeft(2, '0');

    return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year} '
        '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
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

  String _customerValue(
    Map<String, dynamic>? customer,
    List<String> possibleKeys,
    String fallback,
  ) {
    if (customer == null) {
      return fallback;
    }

    for (final key in possibleKeys) {
      final value = customer[key]?.toString().trim();

      if (value != null && value.isNotEmpty) {
        return value;
      }
    }

    return fallback;
  }

  String _customerName(Map<String, dynamic>? customer) {
    final directName = _customerValue(
      customer,
      ['full_name', 'name', 'customer_name'],
      '',
    );

    if (directName.isNotEmpty) {
      return directName;
    }

    final firstName = _customerValue(
      customer,
      ['first_name', 'names'],
      '',
    );

    final lastName = _customerValue(
      customer,
      ['last_name', 'surnames'],
      '',
    );

    final combined = '$firstName $lastName'.trim();

    if (combined.isNotEmpty) {
      return combined;
    }

    final user = Supabase.instance.client.auth.currentUser;
    final metadataName =
        user?.userMetadata?['full_name']?.toString().trim();

    if (metadataName != null && metadataName.isNotEmpty) {
      return metadataName;
    }

    return user?.email ?? 'Cliente';
  }

  Future<Uint8List> _buildPdf(_InvoiceData data) async {
    final document = pw.Document();

    final sale = data.sale;
    final invoiceNumber =
        sale['invoice_number']?.toString().trim().isNotEmpty == true
            ? sale['invoice_number'].toString()
            : 'Venta-${sale['id']}';

    final customerName = _customerName(data.customer);
    final customerEmail = _customerValue(
      data.customer,
      ['email'],
      Supabase.instance.client.auth.currentUser?.email ?? 'No registrado',
    );
    final identification = _customerValue(
      data.customer,
      ['identification', 'identification_number', 'document', 'cedula'],
      'No registrado',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'FARMACIA',
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text('Comprobante de compra'),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'FACTURA',
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(invoiceNumber),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 22),
            pw.Divider(),
            pw.SizedBox(height: 12),
            pw.Text(
              'Datos de la compra',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Table(
              columnWidths: const {
                0: pw.FlexColumnWidth(1),
                1: pw.FlexColumnWidth(2),
              },
              children: [
                _pdfInfoRow('Fecha', _formatDate(sale['created_at'])),
                _pdfInfoRow(
                  'Método de pago',
                  _paymentLabel(sale['payment_method']),
                ),
                _pdfInfoRow('Estado', _statusLabel(sale['status'])),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'Cliente',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Text(customerName),
            pw.Text(customerEmail),
            pw.Text('Identificación: $identification'),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headers: const [
                'Producto',
                'Cantidad',
                'Precio unitario',
                'Subtotal',
              ],
              data: data.details.map((detail) {
                return [
                  detail['product_name']?.toString() ?? 'Producto',
                  detail['quantity']?.toString() ?? '0',
                  _money(detail['unit_price']),
                  _money(detail['subtotal']),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
              ),
              cellPadding: const pw.EdgeInsets.all(7),
              columnWidths: const {
                0: pw.FlexColumnWidth(3),
                1: pw.FlexColumnWidth(1),
                2: pw.FlexColumnWidth(1.4),
                3: pw.FlexColumnWidth(1.4),
              },
            ),
            pw.SizedBox(height: 18),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 230,
                child: pw.Column(
                  children: [
                    _pdfTotalRow('Subtotal', _money(sale['subtotal'])),
                    if (_number(sale['discount']) > 0)
                      _pdfTotalRow(
                        'Descuento',
                        '-${_money(sale['discount'])}',
                      ),
                    pw.Divider(),
                    _pdfTotalRow(
                      'TOTAL',
                      _money(sale['total']),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(height: 30),
            pw.Center(
              child: pw.Text(
                'Gracias por su compra.',
                style: pw.TextStyle(
                  fontStyle: pw.FontStyle.italic,
                ),
              ),
            ),
          ];
        },
      ),
    );

    return document.save();
  }

  pw.TableRow _pdfInfoRow(String label, String value) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Text(
            label,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Text(value),
        ),
      ],
    );
  }

  pw.Widget _pdfTotalRow(
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: bold ? 14 : 11,
    );

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  Future<void> _downloadPdf(_InvoiceData data) async {
    if (_isGeneratingPdf) {
      return;
    }

    setState(() {
      _isGeneratingPdf = true;
    });

    try {
      final bytes = await _buildPdf(data);
      final invoiceNumber =
          data.sale['invoice_number']?.toString().trim().isNotEmpty == true
              ? data.sale['invoice_number'].toString()
              : 'factura-${data.sale['id']}';

      await Printing.layoutPdf(
        name: '$invoiceNumber.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo generar la factura: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingPdf = false;
        });
      }
    }
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de factura'),
      ),
      body: FutureBuilder<_InvoiceData>(
        future: _invoiceFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 100),
                  const Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No se pudo cargar la factura.\n\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Intentar nuevamente'),
                  ),
                ],
              ),
            );
          }

          final data = snapshot.data!;
          final sale = data.sale;
          final invoiceNumber =
              sale['invoice_number']?.toString().trim().isNotEmpty == true
                  ? sale['invoice_number'].toString()
                  : 'Venta #${sale['id']}';

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.receipt_long,
                          size: 54,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'FACTURA',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          invoiceNumber,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _infoTile(
                          icon: Icons.person_outline,
                          label: 'Cliente',
                          value: _customerName(data.customer),
                        ),
                        const Divider(height: 1),
                        _infoTile(
                          icon: Icons.calendar_today_outlined,
                          label: 'Fecha',
                          value: _formatDate(sale['created_at']),
                        ),
                        const Divider(height: 1),
                        _infoTile(
                          icon: Icons.payment_outlined,
                          label: 'Método de pago',
                          value: _paymentLabel(sale['payment_method']),
                        ),
                        const Divider(height: 1),
                        _infoTile(
                          icon: Icons.verified_outlined,
                          label: 'Estado',
                          value: _statusLabel(sale['status']),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Productos',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (data.details.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Esta venta no tiene productos registrados.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ...data.details.map(
                    (detail) => Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.medication_outlined),
                        ),
                        title: Text(
                          detail['product_name']?.toString() ?? 'Producto',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          '${detail['quantity']} × '
                          '${_money(detail['unit_price'])}',
                        ),
                        trailing: Text(
                          _money(detail['subtotal']),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        _TotalRow(
                          label: 'Subtotal',
                          value: _money(sale['subtotal']),
                        ),
                        if (_number(sale['discount']) > 0) ...[
                          const SizedBox(height: 8),
                          _TotalRow(
                            label: 'Descuento',
                            value: '-${_money(sale['discount'])}',
                          ),
                        ],
                        const Divider(height: 24),
                        _TotalRow(
                          label: 'TOTAL',
                          value: _money(sale['total']),
                          emphasized: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _isGeneratingPdf
                      ? null
                      : () => _downloadPdf(data),
                  icon: _isGeneratingPdf
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(
                    _isGeneratingPdf
                        ? 'Generando factura...'
                        : 'Guardar / descargar PDF',
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InvoiceData {
  final Map<String, dynamic> sale;
  final List<Map<String, dynamic>> details;
  final Map<String, dynamic>? customer;

  const _InvoiceData({
    required this.sale,
    required this.details,
    required this.customer,
  });
}

class _TotalRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;

  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: emphasized ? 20 : 15,
      fontWeight: emphasized ? FontWeight.bold : FontWeight.w500,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}
