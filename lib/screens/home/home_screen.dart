import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/app_dependencies.dart';
import '../../models/product.dart';
import '../../repositories/product_repository.dart';
import '../auth/login_screen.dart';
import '../auth/register_screen.dart';
import '../cart/cart_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../orders/my_purchases_screen.dart';
import '../reports/admin_reports_screen.dart';
import '../profile/customer_profile_screen.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ProductRepository _repository = ProductRepository();

  final TextEditingController _searchController =
      TextEditingController();

  late Future<List<Product>> _productsFuture;

  StreamSubscription<AuthState>? _authSubscription;

  List<Product> _allProducts = [];
  List<Product> _filteredProducts = [];

  String? _selectedCategory;

  String? _userName;
  String? _userRole;

  bool _isLoggedIn = false;
  bool _isLoadingUser = true;

  bool get _isAdministrator =>
      _userRole?.toLowerCase() == 'administrador';

  bool get _isCashier =>
      _userRole?.toLowerCase() == 'cajero';

  @override
  void initState() {
    super.initState();

    _productsFuture = _loadProducts();
    _loadUser();

    _authSubscription = Supabase.instance.client.auth
        .onAuthStateChange
        .listen((authState) {
      _loadUser();
    });
  }

  Future<List<Product>> _loadProducts() async {
    final products = await _repository.getProducts();

    _allProducts = products;
    _filteredProducts = products;

    return products;
  }

  Future<void> _loadUser() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoggedIn = false;
        _userName = null;
        _userRole = null;
        _isLoadingUser = false;
      });

      return;
    }

    try {
      final profile = await client
          .from('profiles')
          .select(
            'full_name, role_id, roles(name)',
          )
          .eq('id', user.id)
          .maybeSingle();

      final profileName =
          profile?['full_name']?.toString().trim();

      final metadataName = user.userMetadata?['full_name']
          ?.toString()
          .trim();

      final roleData = profile?['roles'];

      String? roleName;

      if (roleData is Map<String, dynamic>) {
        roleName = roleData['name']?.toString().trim();
      } else if (roleData is Map) {
        roleName = roleData['name']?.toString().trim();
      }

      String userName;

      if (profileName != null && profileName.isNotEmpty) {
        userName = profileName;
      } else if (metadataName != null &&
          metadataName.isNotEmpty) {
        userName = metadataName;
      } else {
        userName = user.email ?? 'Usuario';
      }

      if (!mounted) {
        return;
      }

      final resolvedRole =
        roleName != null && roleName.isNotEmpty
        ? roleName.toLowerCase()
        : 'cliente';

      if (!mounted) {
       return;
      }

      if (resolvedRole == 'administrador') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const AdminDashboardScreen(),
      ),
      (route) => false,
    );
  });

  return;
}

    setState(() {
      _isLoggedIn = true;
      _userName = userName;
      _userRole = resolvedRole;
      _isLoadingUser = false;
  });
    } catch (error) {
    debugPrint('Error cargando perfil y rol: $error');

    if (!mounted) {
    return;
    }

    final metadataName = user.userMetadata?['full_name']
      ?.toString()
      .trim();

    setState(() {
    _isLoggedIn = true;
    _userName =
        metadataName != null && metadataName.isNotEmpty
            ? metadataName
            : user.email ?? 'Usuario';
    _userRole = 'cliente';
    _isLoadingUser = false;
  });
}
  }

  Future<void> _logout() async {
    try {
      await Supabase.instance.client.auth.signOut();

      if (!mounted) {
        return;
      }

      setState(() {
        _isLoggedIn = false;
        _userName = null;
        _userRole = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sesión cerrada correctamente',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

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

  Future<void> _openLogin() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const LoginScreen(),
      ),
    );

    await _loadUser();
  }

  Future<void> _openRegister() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const RegisterScreen(),
      ),
    );

    await _loadUser();
  }

  Future<void> _openAdminDashboard() async {
  if (!_isAdministrator) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No tienes permisos de administrador.',
        ),
        backgroundColor: Colors.red,
      ),
    );

    return;
  }

  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => const AdminDashboardScreen(),
    ),
  );
}

  void _filterProducts(String value) {
    final query = value.trim().toLowerCase();

    setState(() {
      _filteredProducts = _allProducts.where((product) {
        final name = product.name.toLowerCase();
        final genericName =
            product.genericName?.toLowerCase() ?? '';
        final category =
            product.categoryName?.toLowerCase() ?? '';
        final laboratory =
            product.laboratory?.toLowerCase() ?? '';

        final matchesSearch = query.isEmpty ||
            name.contains(query) ||
            genericName.contains(query) ||
            category.contains(query) ||
            laboratory.contains(query);

        final matchesCategory = _selectedCategory == null ||
            category == _selectedCategory!.toLowerCase();

        return matchesSearch && matchesCategory;
      }).toList();
    });
  }

  void _selectCategory(String? category) {
    setState(() {
      _selectedCategory = category;
    });

    _filterProducts(_searchController.text);
  }

  Future<void> _reloadProducts() async {
    final future = _loadProducts();

    setState(() {
      _productsFuture = future;
    });

    await future;
  }

  void _addToCart(Product product) {
    cartService.addProduct(product);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${product.name} agregado al carrito',
        ),
        duration: const Duration(seconds: 1),
      ),
    );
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

  String _roleLabel() {
    switch (_userRole?.toLowerCase()) {
      case 'administrador':
        return 'Administrador';

      case 'cajero':
        return 'Cajero';

      default:
        return 'Cliente';
    }
  }

  IconData _roleIcon() {
    if (_isAdministrator) {
      return Icons.admin_panel_settings;
    }

    if (_isCashier) {
      return Icons.point_of_sale;
    }

    return Icons.person;
  }

  List<PopupMenuEntry<String>> _buildGuestMenu() {
    return const [
      PopupMenuItem<String>(
        value: 'login',
        child: ListTile(
          leading: Icon(Icons.login),
          title: Text('Iniciar sesión'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      PopupMenuItem<String>(
        value: 'register',
        child: ListTile(
          leading: Icon(Icons.person_add_outlined),
          title: Text('Crear cuenta'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ];
  }

  List<PopupMenuEntry<String>> _buildAdministratorMenu() {
    return [
      PopupMenuItem<String>(
        enabled: false,
        child: ListTile(
          leading: CircleAvatar(
            child: Icon(_roleIcon()),
          ),
          title: Text(
            _userName ?? 'Administrador',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(_roleLabel()),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
        value: 'admin_panel',
        child: ListTile(
          leading: Icon(Icons.dashboard_outlined),
          title: Text('Panel administrativo'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'products',
        child: ListTile(
          leading: Icon(Icons.medication_outlined),
          title: Text('Gestionar productos'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'categories',
        child: ListTile(
          leading: Icon(Icons.category_outlined),
          title: Text('Gestionar categorías'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'inventory',
        child: ListTile(
          leading: Icon(Icons.inventory_2_outlined),
          title: Text('Inventario'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'sales',
        child: ListTile(
          leading: Icon(Icons.point_of_sale_outlined),
          title: Text('Ventas'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'users',
        child: ListTile(
          leading: Icon(Icons.manage_accounts_outlined),
          title: Text('Usuarios'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'reports',
        child: ListTile(
          leading: Icon(Icons.bar_chart_outlined),
          title: Text('Reportes'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
        value: 'profile',
        child: ListTile(
          leading: Icon(Icons.person_outline),
          title: Text('Mi perfil'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'logout',
        child: ListTile(
          leading: Icon(Icons.logout),
          title: Text('Cerrar sesión'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ];
  }

  List<PopupMenuEntry<String>> _buildCashierMenu() {
    return [
      PopupMenuItem<String>(
        enabled: false,
        child: ListTile(
          leading: CircleAvatar(
            child: Icon(_roleIcon()),
          ),
          title: Text(
            _userName ?? 'Cajero',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(_roleLabel()),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
        value: 'sales',
        child: ListTile(
          leading: Icon(Icons.point_of_sale_outlined),
          title: Text('Registrar venta'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'inventory',
        child: ListTile(
          leading: Icon(Icons.inventory_2_outlined),
          title: Text('Consultar inventario'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
        value: 'profile',
        child: ListTile(
          leading: Icon(Icons.person_outline),
          title: Text('Mi perfil'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'logout',
        child: ListTile(
          leading: Icon(Icons.logout),
          title: Text('Cerrar sesión'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ];
  }

  List<PopupMenuEntry<String>> _buildCustomerMenu() {
    return [
      PopupMenuItem<String>(
        enabled: false,
        child: ListTile(
          leading: CircleAvatar(
            child: Icon(_roleIcon()),
          ),
          title: Text(
            _userName ?? 'Cliente',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(_roleLabel()),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem<String>(
        value: 'profile',
        child: ListTile(
          leading: Icon(Icons.person_outline),
          title: Text('Mi perfil'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'purchases',
        child: ListTile(
          leading: Icon(Icons.receipt_long_outlined),
          title: Text('Mis compras'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      const PopupMenuItem<String>(
        value: 'logout',
        child: ListTile(
          leading: Icon(Icons.logout),
          title: Text('Cerrar sesión'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ];
  }

  List<PopupMenuEntry<String>> _buildUserMenu() {
    if (!_isLoggedIn) {
      return _buildGuestMenu();
    }

    if (_isAdministrator) {
      return _buildAdministratorMenu();
    }

    if (_isCashier) {
      return _buildCashierMenu();
    }

    return _buildCustomerMenu();
  }

  Future<void> _handleMenuOption(String value) async {
    switch (value) {
      case 'login':
        await _openLogin();
        break;

      case 'register':
        await _openRegister();
        break;

      case 'logout':
        await _logout();
        break;

      case 'profile':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const CustomerProfileScreen(),
          ),
        );
        break;

      case 'purchases':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const MyPurchasesScreen(),
          ),
        );
        break;
        
      case 'admin_panel':
        await _openAdminDashboard();
        break;

      case 'products':
        _showPendingModule('Gestión de productos');
        break;

      case 'categories':
        _showPendingModule('Gestión de categorías');
        break;

      case 'inventory':
        _showPendingModule('Inventario');
        break;

      case 'sales':
        _showPendingModule('Ventas');
        break;

      case 'users':
        _showPendingModule('Usuarios');
        break;

      case 'reports':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const AdminReportsScreen(),
          ),
        );
      break;
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  List<String> _availableCategories() {
    final categories = _allProducts
        .map((product) => product.categoryName?.trim())
        .whereType<String>()
        .where((category) => category.isNotEmpty)
        .toSet()
        .toList();

    categories.sort();
    return categories;
  }

  Widget _buildWelcomeBanner() {
    final displayName = _userName?.split(' ').first ?? 'Cliente';

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xff146C43),
            Color(0xff2A8B5E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xff146C43).withOpacity(0.18),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isLoggedIn
                      ? '¡Hola, $displayName! 👋'
                      : 'Bienvenido a FarmaServices',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Encuentra medicamentos, vitaminas y productos para cuidar tu salud.',
                  style: TextStyle(
                    color: Color(0xffE8F5EE),
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 72,
            height: 72,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.16),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Image.asset(
              'assets/images/logoapp.png',
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBox() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xffDDE5E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _filterProducts,
        decoration: InputDecoration(
          hintText: 'Buscar medicamento, categoría o laboratorio',
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xff146C43),
          ),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  onPressed: () {
                    _searchController.clear();
                    _filterProducts('');
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryFilters() {
    final categories = _availableCategories();

    if (categories.isEmpty) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Todos'),
              avatar: const Icon(Icons.apps_rounded, size: 18),
              selected: _selectedCategory == null,
              onSelected: (_) => _selectCategory(null),
            ),
          ),
          ...categories.map(
            (category) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category),
                avatar: const Icon(
                  Icons.medication_liquid_outlined,
                  size: 18,
                ),
                selected: _selectedCategory == category,
                onSelected: (_) => _selectCategory(category),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(
    Product product, {
    required bool mobile,
  }) {
    final isAvailable = product.stock > 0;
    final imageUrl = product.imageUrl?.trim() ?? '';

    Widget productImage({
      required double width,
      required double height,
    }) {
      return Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xffF3F8F5),
          borderRadius: BorderRadius.circular(18),
        ),
        child: imageUrl.isEmpty
            ? const Icon(
                Icons.medication_outlined,
                size: 44,
                color: Color(0xff146C43),
              )
            : Image.network(
                imageUrl,
                fit: BoxFit.contain,
                loadingBuilder: (
                  context,
                  child,
                  loadingProgress,
                ) {
                  if (loadingProgress == null) {
                    return child;
                  }

                  return const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    ),
                  );
                },
                errorBuilder: (
                  context,
                  error,
                  stackTrace,
                ) {
                  return const Icon(
                    Icons.broken_image_outlined,
                    size: 40,
                    color: Color(0xff146C43),
                  );
                },
              ),
      );
    }

    Widget stockChip() {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 9,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: isAvailable
              ? const Color(0xffE8F5EE)
              : const Color(0xffFDECEC),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          isAvailable ? 'Stock: ${product.stock}' : 'Agotado',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isAvailable
                ? const Color(0xff146C43)
                : const Color(0xffB42318),
          ),
        ),
      );
    }

    if (mobile) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xffE3EAE6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.045),
              blurRadius: 16,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              productImage(
                width: 96,
                height: 96,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xff1F2937),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product.categoryName ??
                          'Sin categoría',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xff6B7280),
                      ),
                    ),
                    const SizedBox(height: 8),
                    stockChip(),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '\$${product.price.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xff146C43),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 42,
                          child: FilledButton(
                            onPressed: isAvailable
                                ? () => _addToCart(product)
                                : null,
                            style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(
                                horizontal: 15,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(13),
                              ),
                            ),
                            child: const Icon(
                              Icons.add_shopping_cart_rounded,
                              size: 20,
                            ),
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

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffE4EAE7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.045),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Container(
              width: double.infinity,
              color: const Color(0xffF3F8F5),
              padding: const EdgeInsets.all(14),
              child: imageUrl.isEmpty
                  ? const Icon(
                      Icons.medication_outlined,
                      size: 58,
                      color: Color(0xff146C43),
                    )
                  : Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (
                        context,
                        child,
                        loadingProgress,
                      ) {
                        if (loadingProgress == null) {
                          return child;
                        }

                        return const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        );
                      },
                      errorBuilder: (
                        context,
                        error,
                        stackTrace,
                      ) {
                        return const Icon(
                          Icons.broken_image_outlined,
                          size: 52,
                          color: Color(0xff146C43),
                        );
                      },
                    ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                14,
                13,
                14,
                14,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff1F2937),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    product.categoryName ??
                        'Sin categoría',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xff6B7280),
                    ),
                  ),
                  const Spacer(),
                  stockChip(),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '\$${product.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Color(0xff146C43),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 40,
                        child: FilledButton.icon(
                          onPressed: isAvailable
                              ? () => _addToCart(product)
                              : null,
                          style: FilledButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(
                              horizontal: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.add_shopping_cart_rounded,
                            size: 18,
                          ),
                          label: const Text('Agregar'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: cartService,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Image.asset(
                  'assets/images/logoapp.png',
                  width: 36,
                  height: 36,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 10),
                const Text(
                  'FarmaServices',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    tooltip: 'Carrito',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CartScreen(),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.shopping_cart_outlined,
                    ),
                  ),
                  if (cartService.totalItems > 0)
                    Positioned(
                      right: 5,
                      top: 5,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.red,
                        ),
                        child: Text(
                          '${cartService.totalItems}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Opciones',
                onSelected: _handleMenuOption,
                itemBuilder: (context) => _buildUserMenu(),
              ),
            ],
          ),
          floatingActionButton: cartService.totalItems > 0
              ? FloatingActionButton.extended(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CartScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.shopping_cart_checkout_rounded),
                  label: Text(
                    'Ver carrito (${cartService.totalItems})',
                  ),
                )
              : null,
          body: FutureBuilder<List<Product>>(
            future: _productsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Error al cargar medicamentos:\n${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;

                  final isMobile = width < 600;

                  final crossAxisCount = isMobile
                      ? 1
                      : width >= 1200
                          ? 4
                          : width >= 820
                              ? 3
                              : 2;

                  final childAspectRatio = isMobile
                      ? 2.45
                      : width >= 820
                          ? 0.82
                          : 0.78;

                  final horizontalPadding =
                      isMobile ? 12.0 : 18.0;

                  return RefreshIndicator(
                    onRefresh: _reloadProducts,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            14,
                            horizontalPadding,
                            0,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate(
                              [
                                if (!isMobile) ...[
                                  _buildWelcomeBanner(),
                                  const SizedBox(height: 18),
                                ],
                                _buildSearchBox(),
                                if (_isLoadingUser) ...[
                                  const SizedBox(height: 12),
                                  const LinearProgressIndicator(),
                                ],
                                const SizedBox(height: 16),
                                _buildCategoryFilters(),
                                const SizedBox(height: 24),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Medicamentos',
                                        style: TextStyle(
                                          fontSize:
                                              isMobile ? 22 : 24,
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xff1F2937),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${_filteredProducts.length} productos',
                                      style: const TextStyle(
                                        color: Color(0xff6B7280),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                              ],
                            ),
                          ),
                        ),
                        if (_filteredProducts.isEmpty)
                          const SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: Padding(
                                padding: EdgeInsets.all(30),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_off_rounded,
                                      size: 58,
                                      color: Color(0xff9CA3AF),
                                    ),
                                    SizedBox(height: 12),
                                    Text(
                                      'No se encontraron medicamentos',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              0,
                              horizontalPadding,
                              cartService.totalItems > 0
                                  ? 100
                                  : 28,
                            ),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                childAspectRatio: childAspectRatio,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  return _buildProductCard(
                                    _filteredProducts[index],
                                    mobile: isMobile,
                                  );
                                },
                                childCount: _filteredProducts.length,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
