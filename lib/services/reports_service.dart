import 'package:supabase_flutter/supabase_flutter.dart';

class ProductReportItem {
  final String name;
  final int quantity;
  final double total;

  const ProductReportItem({
    required this.name,
    required this.quantity,
    required this.total,
  });
}

class PaymentReportItem {
  final String method;
  final int quantity;
  final double total;

  const PaymentReportItem({
    required this.method,
    required this.quantity,
    required this.total,
  });
}

class DailySalesReportItem {
  final DateTime date;
  final double total;
  final int salesCount;

  const DailySalesReportItem({
    required this.date,
    required this.total,
    required this.salesCount,
  });
}

class ReportsData {
  final double totalSales;
  final int salesCount;
  final int productsSold;
  final int uniqueCustomers;
  final List<ProductReportItem> topProducts;
  final List<PaymentReportItem> paymentMethods;
  final List<DailySalesReportItem> dailySales;

  const ReportsData({
    required this.totalSales,
    required this.salesCount,
    required this.productsSold,
    required this.uniqueCustomers,
    required this.topProducts,
    required this.paymentMethods,
    required this.dailySales,
  });

  factory ReportsData.empty() {
    return const ReportsData(
      totalSales: 0,
      salesCount: 0,
      productsSold: 0,
      uniqueCustomers: 0,
      topProducts: [],
      paymentMethods: [],
      dailySales: [],
    );
  }
}

class ReportsService {
  final SupabaseClient _supabase;

  ReportsService({SupabaseClient? supabase})
      : _supabase = supabase ?? Supabase.instance.client;

  Future<ReportsData> getReports({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final start = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    );

    final endExclusive = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
    ).add(const Duration(days: 1));

    final salesResponse = await _supabase
        .from('sales')
        .select(
          'id, total, customer_id, created_at, status',
        )
        .gte('created_at', start.toIso8601String())
        .lt('created_at', endExclusive.toIso8601String())
        .eq('status', 'COMPLETED')
        .order('created_at', ascending: true);

    final sales = List<Map<String, dynamic>>.from(salesResponse);

    if (sales.isEmpty) {
      return ReportsData.empty();
    }

    final saleIds = sales
        .map((sale) => sale['id'])
        .where((id) => id != null)
        .toList();

    final detailsResponse = await _supabase
        .from('sale_details')
        .select(
          'sale_id, product_id, product_name, quantity, unit_price, subtotal',
        )
        .inFilter('sale_id', saleIds);

    final details = List<Map<String, dynamic>>.from(detailsResponse);

    final paymentsResponse = await _supabase
        .from('payments')
        .select(
          'sale_id, method, amount, status',
        )
        .inFilter('sale_id', saleIds)
        .eq('status', 'PAID');

    final payments = List<Map<String, dynamic>>.from(paymentsResponse);

    double totalSales = 0;

    for (final sale in sales) {
      totalSales += _toDouble(sale['total']);
    }

    final customerIds = sales
        .map((sale) => sale['customer_id'])
        .where((id) => id != null)
        .map((id) => id.toString())
        .toSet();

    int productsSold = 0;

    final Map<String, _ProductAccumulator> productAccumulator = {};

    for (final detail in details) {
      final quantity = _toInt(detail['quantity']);
      final subtotal = _toDouble(detail['subtotal']);
      final productName =
          detail['product_name']?.toString().trim().isNotEmpty == true
              ? detail['product_name'].toString().trim()
              : 'Producto sin nombre';

      productsSold += quantity;

      final current = productAccumulator[productName];

      if (current == null) {
        productAccumulator[productName] = _ProductAccumulator(
          quantity: quantity,
          total: subtotal,
        );
      } else {
        current.quantity += quantity;
        current.total += subtotal;
      }
    }

    final topProducts = productAccumulator.entries
        .map(
          (entry) => ProductReportItem(
            name: entry.key,
            quantity: entry.value.quantity,
            total: entry.value.total,
          ),
        )
        .toList()
      ..sort((a, b) => b.quantity.compareTo(a.quantity));

    final Map<String, _PaymentAccumulator> paymentAccumulator = {};

    for (final payment in payments) {
      final method = payment['method']?.toString().trim().toUpperCase() ??
          'NO REGISTRADO';

      final amount = _toDouble(payment['amount']);

      final current = paymentAccumulator[method];

      if (current == null) {
        paymentAccumulator[method] = _PaymentAccumulator(
          quantity: 1,
          total: amount,
        );
      } else {
        current.quantity += 1;
        current.total += amount;
      }
    }

    final paymentMethods = paymentAccumulator.entries
        .map(
          (entry) => PaymentReportItem(
            method: entry.key,
            quantity: entry.value.quantity,
            total: entry.value.total,
          ),
        )
        .toList()
      ..sort((a, b) => b.quantity.compareTo(a.quantity));

    final Map<DateTime, _DailyAccumulator> dailyAccumulator = {};

    for (final sale in sales) {
      final createdAtText = sale['created_at']?.toString();
      final createdAt = DateTime.tryParse(createdAtText ?? '');

      if (createdAt == null) continue;

      final localDate = createdAt.toLocal();

      final day = DateTime(
        localDate.year,
        localDate.month,
        localDate.day,
      );

      final current = dailyAccumulator[day];

      if (current == null) {
        dailyAccumulator[day] = _DailyAccumulator(
          total: _toDouble(sale['total']),
          salesCount: 1,
        );
      } else {
        current.total += _toDouble(sale['total']);
        current.salesCount += 1;
      }
    }

    final dailySales = dailyAccumulator.entries
        .map(
          (entry) => DailySalesReportItem(
            date: entry.key,
            total: entry.value.total,
            salesCount: entry.value.salesCount,
          ),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return ReportsData(
      totalSales: totalSales,
      salesCount: sales.length,
      productsSold: productsSold,
      uniqueCustomers: customerIds.length,
      topProducts: topProducts.take(10).toList(),
      paymentMethods: paymentMethods,
      dailySales: dailySales,
    );
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class _ProductAccumulator {
  int quantity;
  double total;

  _ProductAccumulator({
    required this.quantity,
    required this.total,
  });
}

class _PaymentAccumulator {
  int quantity;
  double total;

  _PaymentAccumulator({
    required this.quantity,
    required this.total,
  });
}

class _DailyAccumulator {
  double total;
  int salesCount;

  _DailyAccumulator({
    required this.total,
    required this.salesCount,
  });
}