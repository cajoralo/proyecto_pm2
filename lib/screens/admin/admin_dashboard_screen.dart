import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../home/home_screen.dart';
import '../products/admin_products_screen.dart';
import '../categories/admin_categories_screen.dart';
import '../inventory/admin_inventory_screen.dart';
import '../sales/admin_sales_screen.dart';
import '../reports/admin_reports_screen.dart';
import '../profile/admin_profile_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState
    extends State<AdminDashboardScreen> {
  final SupabaseClient _client = Supabase.instance.client;

  String _adminName = 'Administrador';
  bool _isLoadingName = true;
  bool _isLoadingStats = true;

  double _todaySales = 0;
  double _monthSales = 0;
  int _customersCount = 0;
  int _lowStockCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    await Future.wait([
      _loadAdminName(),
      _loadStatistics(),
    ]);
  }

  Future<void> _loadAdminName() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      if (!mounted) return;

      setState(() {
        _isLoadingName = false;
      });
      return;
    }

    try {
      final profile = await _client
          .from('profiles')
          .select('full_name, created_at, role_id')
          .eq('id', user.id)
          .maybeSingle();

      final profileName =
          profile?['full_name']?.toString().trim();

      final metadataName =
          user.userMetadata?['full_name']
              ?.toString()
              .trim();

      String resolvedName;

      if (profileName != null && profileName.isNotEmpty) {
        resolvedName = profileName;
      } else if (metadataName != null &&
          metadataName.isNotEmpty) {
        resolvedName = metadataName;
      } else {
        resolvedName = user.email ?? 'Administrador';
      }

      if (!mounted) return;

      setState(() {
        _adminName = resolvedName;
        _isLoadingName = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _adminName = user.email ?? 'Administrador';
        _isLoadingName = false;
      });
    }
  }

  Future<void> _loadStatistics() async {
    if (mounted) {
      setState(() {
        _isLoadingStats = true;
      });
    }

    try {
      final now = DateTime.now();

      final startOfToday = DateTime(
        now.year,
        now.month,
        now.day,
      );

      final startOfTomorrow =
          startOfToday.add(const Duration(days: 1));

      final startOfMonth = DateTime(
        now.year,
        now.month,
        1,
      );

      final nextMonth = now.month == 12
          ? DateTime(now.year + 1, 1, 1)
          : DateTime(now.year, now.month + 1, 1);

      final results = await Future.wait([
        _client
            .from('sales')
            .select('total')
            .gte(
              'created_at',
              startOfToday.toUtc().toIso8601String(),
            )
            .lt(
              'created_at',
              startOfTomorrow.toUtc().toIso8601String(),
            )
            .neq('status', 'CANCELLED'),
        _client
            .from('sales')
            .select('total')
            .gte(
              'created_at',
              startOfMonth.toUtc().toIso8601String(),
            )
            .lt(
              'created_at',
              nextMonth.toUtc().toIso8601String(),
            )
            .neq('status', 'CANCELLED'),
        _client
            .from('customers')
            .select('id')
            .eq('is_active', true),
        _client
            .from('products')
            .select('id, stock, minimum_stock')
            .eq('is_active', true),
      ]);

      final todayRows =
          List<Map<String, dynamic>>.from(results[0] as List);

      final monthRows =
          List<Map<String, dynamic>>.from(results[1] as List);

      final customers =
          List<Map<String, dynamic>>.from(results[2] as List);

      final products =
          List<Map<String, dynamic>>.from(results[3] as List);

      final todayTotal = todayRows.fold<double>(
        0,
        (sum, row) =>
            sum +
            (double.tryParse(
                  row['total']?.toString() ?? '0',
                ) ??
                0),
      );

      final monthTotal = monthRows.fold<double>(
        0,
        (sum, row) =>
            sum +
            (double.tryParse(
                  row['total']?.toString() ?? '0',
                ) ??
                0),
      );

      final lowStock = products.where((product) {
        final stock =
            int.tryParse(product['stock']?.toString() ?? '0') ??
                0;

        final minimumStock = int.tryParse(
              product['minimum_stock']?.toString() ?? '0',
            ) ??
            0;

        return stock <= minimumStock;
      }).length;

      if (!mounted) return;

      setState(() {
        _todaySales = todayTotal;
        _monthSales = monthTotal;
        _customersCount = customers.length;
        _lowStockCount = lowStock;
        _isLoadingStats = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoadingStats = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudieron cargar las estadísticas: $error',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showPendingModule(String moduleName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'El módulo "$moduleName" se creará a continuación.',
        ),
      ),
    );
  }

  Future<void> _handleMenuOption(String value) async {
    if (value == 'profile') {
      await Navigator.push(
        context,
       MaterialPageRoute(
        builder: (_) => const AdminProfileScreen(),
      ),
    );
    return;
}

    if (value == 'logout') {
      try {
        await _client.auth.signOut();

        if (!mounted) return;

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => const HomeScreen(),
          ),
          (route) => false,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sesión cerrada correctamente',
            ),
            backgroundColor: Colors.green,
          ),
        );
      } catch (error) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo cerrar la sesión: $error',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openModule(String moduleValue) async {
    Widget? screen;

    switch (moduleValue) {
      case 'products':
        screen = const AdminProductsScreen();
        break;
      case 'categories':
        screen = const AdminCategoriesScreen();
        break;
      case 'inventory':
        screen = const AdminInventoryScreen();
        break;
      case 'sales':
        screen = const AdminSalesScreen();
        break;
      case 'reports':
        screen = const AdminReportsScreen();
        break;
    }

    if (screen == null) {
      final moduleName = moduleValue == 'users'
          ? 'Clientes'
          : 'Reportes';

      _showPendingModule(moduleName);
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => screen!,
      ),
    );

    await _loadStatistics();
  }

  @override
  Widget build(BuildContext context) {
    final modules = <AdminModule>[
      const AdminModule(
        title: 'Productos',
        description:
            'Agregar, editar y desactivar medicamentos.',
        icon: Icons.medication_outlined,
        value: 'products',
      ),
      const AdminModule(
        title: 'Categorías',
        description:
            'Administrar categorías de medicamentos.',
        icon: Icons.category_outlined,
        value: 'categories',
      ),
      const AdminModule(
        title: 'Inventario',
        description:
            'Controlar existencias y movimientos.',
        icon: Icons.inventory_2_outlined,
        value: 'inventory',
      ),
      const AdminModule(
        title: 'Ventas',
        description:
            'Consultar las compras realizadas por los clientes.',
        icon: Icons.receipt_long_outlined,
        value: 'sales',
      ),

      /*const AdminModule(
        title: 'Clientes',
        description:
            'Consultar y administrar clientes registrados.',
        icon: Icons.people_outline,
        value: 'users',
      ),
      */
      const AdminModule(
        title: 'Reportes',
        description:
            'Ver estadísticas y resultados de la farmacia.',
        icon: Icons.bar_chart_outlined,
        value: 'reports',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 18,
        title: Row(
          children: [
            Image.asset(
              'assets/images/logoapp.png',
              width: 34,
              height: 34,
            ),
            const SizedBox(width: 10),
            const Text(
              'FarmaServices',
              style: TextStyle(
                color: Color(0xff146C43),
                fontWeight: FontWeight.w700,
                fontSize: 21,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loadDashboard,
            icon: const Icon(
            Icons.refresh_rounded,
            color: Color(0xff146C43),
          ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            icon: const Icon(
              Icons.more_vert_rounded,
              color: Color(0xff146C43),
            ),
            onSelected: _handleMenuOption,
            itemBuilder: (context) {
              return const [
                PopupMenuItem<String>(
                  value: 'profile',
                  child: ListTile(
                    leading: Icon(Icons.person_outline),
                    title: Text('Mi perfil'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'logout',
                  child: ListTile(
                    leading: Icon(Icons.logout),
                    title: Text('Cerrar sesión'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ];
            },
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadDashboard,
          child: LayoutBuilder(
            builder: (context, constraints) {
              int moduleColumns = 1;
              int statsColumns = 2;

              if (constraints.maxWidth >= 1000) {
                moduleColumns = 3;
                statsColumns = 4;
              } else if (constraints.maxWidth >= 650) {
                moduleColumns = 2;
                statsColumns = 4;
              }

              return SingleChildScrollView(
                physics:
                    const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 1200,
                    ),
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        if (_isLoadingName)
                          const LinearProgressIndicator(),

                        if (!_isLoadingName) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xffEAF9F3),
                                  Color(0xffF8FFF9),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.08),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 70,
                                  height: 70,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Image.asset(
                                      'assets/images/logoapp.png',
                                    ),
                                  ),
                                ),

                                const SizedBox(width: 18),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '¡Bienvenido, $_adminName!',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),

                                      const SizedBox(height: 6),

                                      const Text(
                                        'Administrador',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: Colors.black54,
                                        ),
                                      ),

                                      const SizedBox(height: 8),

                                      Text(
                                        'Hoy es ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                                        style: const TextStyle(
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],

                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Resumen general',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
                                      fontWeight:
                                          FontWeight.bold,
                                    ),
                              ),
                            ),
                            if (_isLoadingStats)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        GridView.count(
                          shrinkWrap: true,
                          physics:
                              const NeverScrollableScrollPhysics(),
                          crossAxisCount: statsColumns,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio:
                              constraints.maxWidth < 450
                                  ? 1.15
                                  : 1.3,
                          children: [
                            DashboardStatCard(
                              title: 'Ventas de hoy',
                              value:
                                  '\$${_todaySales.toStringAsFixed(2)}',
                              icon: Icons.today_outlined,
                            ),
                            DashboardStatCard(
                              title: 'Ventas del mes',
                              value:
                                  '\$${_monthSales.toStringAsFixed(2)}',
                              icon:
                                  Icons.calendar_month_outlined,
                            ),
                            DashboardStatCard(
                              title: 'Clientes activos',
                              value: '$_customersCount',
                              icon: Icons.people_outline,
                            ),
                            DashboardStatCard(
                              title: 'Stock bajo',
                              value: '$_lowStockCount',
                              icon:
                                  Icons.warning_amber_outlined,
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),

                        Text(
                          'Administración de la farmacia',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Selecciona el módulo que deseas gestionar.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyLarge,
                        ),
                        const SizedBox(height: 24),

                        GridView.builder(
                          shrinkWrap: true,
                          physics:
                              const NeverScrollableScrollPhysics(),
                          itemCount: modules.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: moduleColumns,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            mainAxisExtent:
                              constraints.maxWidth < 500 ? 250 : 220,
                          ),
                          itemBuilder: (context, index) {
                            final module = modules[index];

                            return AdminModuleCard(
                              module: module,
                              onPressed: () {
                                _openModule(module.value);
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class AdminModule {
  final String title;
  final String description;
  final IconData icon;
  final String value;

  const AdminModule({
    required this.title,
    required this.description,
    required this.icon,
    required this.value,
  });
}

class AdminModuleCard extends StatelessWidget {
  final AdminModule module;
  final VoidCallback onPressed;

  const AdminModuleCard({
    super.key,
    required this.module,
    required this.onPressed,
  });

  @override
Widget build(BuildContext context) {
  return Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: const Color(0xffE2ECE8),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 16,
          offset: const Offset(0, 7),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xffE8F7F2),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(
                  module.icon,
                  size: 29,
                  color: const Color(0xff146C43),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                module.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xff1F2937),
                    ),
              ),
              const SizedBox(height: 7),
              Expanded(
                child: Text(
                  module.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(
                        height: 1.35,
                        color: const Color(0xff6B7280),
                      ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: const [
                  Text(
                    'Abrir',
                    style: TextStyle(
                      color: Color(0xff146C43),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: Color(0xff146C43),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
}

class DashboardStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const DashboardStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
Widget build(BuildContext context) {
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: const Color(0xffE3ECE8),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
            size: 24,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: const Color(0xff1F2937),
              ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(
                color: const Color(0xff6B7280),
                fontWeight: FontWeight.w500,
              ),
        ),
      ],
    ),
  );
  }
}
