import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/app_dependencies.dart';
import '../auth/login_screen.dart';
import '../checkout/checkout_screen.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  Future<void> _continueToPayment(BuildContext context) async {
    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      final goToLogin = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(
              Icons.login_outlined,
              size: 48,
              color: Color(0xff146C43),
            ),
            title: const Text('Inicia sesión'),
            content: const Text(
              'Debes iniciar sesión para continuar con la compra.',
              textAlign: TextAlign.center,
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, true),
                child: const Text('Iniciar sesión'),
              ),
            ],
          );
        },
      );

      if (goToLogin != true || !context.mounted) {
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
      );

      if (!context.mounted) {
        return;
      }

      final loggedUser =
          Supabase.instance.client.auth.currentUser;

      if (loggedUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se inició sesión. La compra no puede continuar.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }

    if (!context.mounted) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CheckoutScreen(),
      ),
    );
  }

  void _increaseQuantity(
    BuildContext context,
    dynamic item,
  ) {
    if (item.quantity >= item.product.stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Solo hay ${item.product.stock} unidades disponibles.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    cartService.increaseQuantity(item.product);
  }

  Future<void> _removeProduct(
    BuildContext context,
    dynamic item,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.delete_outline,
            size: 48,
            color: Colors.red,
          ),
          title: const Text('Eliminar producto'),
          content: Text(
            '¿Deseas eliminar "${item.product.name}" del carrito?',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    final quantityToRemove = item.quantity as int;

    for (var i = 0; i < quantityToRemove; i++) {
      cartService.decreaseQuantity(item.product);
    }

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${item.product.name} eliminado del carrito',
        ),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _clearCart(
    BuildContext context,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.delete_sweep_outlined,
            size: 52,
            color: Colors.red,
          ),
          title: const Text('Vaciar carrito'),
          content: const Text(
            '¿Estás seguro de eliminar todos los productos del carrito?',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Vaciar carrito'),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    cartService.clear();

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Carrito vaciado correctamente',
        ),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: cartService,
      builder: (context, _) {
        final items = cartService.items;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Carrito',
              style: TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: [
              if (items.isNotEmpty)
                IconButton(
                  tooltip: 'Vaciar carrito',
                  onPressed: () => _clearCart(context),
                  icon: const Icon(
                    Icons.delete_sweep_outlined,
                  ),
                ),
            ],
          ),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: items.isEmpty
                ? _EmptyCart(
                    key: const ValueKey('empty-cart'),
                    onContinueShopping: () {
                      Navigator.pop(context);
                    },
                  )
                : LayoutBuilder(
                    key: const ValueKey('cart-content'),
                    builder: (context, constraints) {
                      final desktop =
                          constraints.maxWidth >= 980;

                      final list = _CartItemsList(
                        items: items,
                        onIncrease: (item) {
                          _increaseQuantity(
                            context,
                            item,
                          );
                        },
                        onDecrease: (item) {
                          cartService.decreaseQuantity(
                            item.product,
                          );
                        },
                        onRemove: (item) {
                          _removeProduct(
                            context,
                            item,
                          );
                        },
                      );

                      final summary = _CartSummary(
                        totalItems:
                            cartService.totalItems,
                        total: cartService.total,
                        onCheckout: () {
                          _continueToPayment(context);
                        },
                        onContinueShopping: () {
                          Navigator.pop(context);
                        },
                      );

                      if (!desktop) {
                        return Column(
                          children: [
                            Expanded(child: list),
                            summary,
                          ],
                        );
                      }

                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 1250,
                          ),
                          child: Padding(
                            padding:
                                const EdgeInsets.all(20),
                            child: Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 7,
                                  child: list,
                                ),
                                const SizedBox(width: 22),
                                SizedBox(
                                  width: 360,
                                  child: summary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}

class _CartItemsList extends StatelessWidget {
  final List<dynamic> items;
  final ValueChanged<dynamic> onIncrease;
  final ValueChanged<dynamic> onDecrease;
  final ValueChanged<dynamic> onRemove;

  const _CartItemsList({
    required this.items,
    required this.onIncrease,
    required this.onDecrease,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        16,
        18,
        16,
        24,
      ),
      itemCount: items.length,
      separatorBuilder: (_, __) =>
          const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final item = items[index];
        final imageUrl =
            item.product.imageUrl?.trim() ?? '';

        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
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
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxWidth < 560;

                final productImage = Container(
                  width: compact ? 78 : 96,
                  height: compact ? 78 : 96,
                  decoration: BoxDecoration(
                    color: const Color(0xffF3F7F5),
                    borderRadius:
                        BorderRadius.circular(18),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageUrl.isEmpty
                      ? const Icon(
                          Icons.medication_outlined,
                          color: Color(0xff146C43),
                          size: 38,
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (
                            context,
                            error,
                            stackTrace,
                          ) {
                            return const Icon(
                              Icons.broken_image_outlined,
                              color: Color(0xff146C43),
                              size: 36,
                            );
                          },
                        ),
                );

                final productInfo = Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xff1F2937),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '\$${item.product.price.toStringAsFixed(2)} por unidad',
                      style: const TextStyle(
                        color: Color(0xff6B7280),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Subtotal: \$${item.subtotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xff146C43),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xffE8F4ED),
                        borderRadius:
                            BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Stock: ${item.product.stock}',
                        style: const TextStyle(
                          color: Color(0xff146C43),
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                );

                final controls = Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xffF3F6F4),
                        borderRadius:
                            BorderRadius.circular(15),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Disminuir',
                            onPressed: () =>
                                onDecrease(item),
                            icon: const Icon(
                              Icons.remove_rounded,
                            ),
                            visualDensity:
                                VisualDensity.compact,
                          ),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${item.quantity}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight:
                                    FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Aumentar',
                            onPressed: () =>
                                onIncrease(item),
                            icon: const Icon(
                              Icons.add_rounded,
                            ),
                            visualDensity:
                                VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => onRemove(item),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Eliminar',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );

                if (compact) {
                  return Column(
                    children: [
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          productImage,
                          const SizedBox(width: 13),
                          Expanded(child: productInfo),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          controls,
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment:
                      CrossAxisAlignment.center,
                  children: [
                    productImage,
                    const SizedBox(width: 16),
                    Expanded(child: productInfo),
                    const SizedBox(width: 16),
                    controls,
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _CartSummary extends StatelessWidget {
  final int totalItems;
  final double total;
  final VoidCallback onCheckout;
  final VoidCallback onContinueShopping;

  const _CartSummary({
    required this.totalItems,
    required this.total,
    required this.onCheckout,
    required this.onContinueShopping,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: const Color(0xffE3EAE6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Resumen de compra',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            _SummaryRow(
              label: 'Productos',
              value: '$totalItems',
            ),
            const SizedBox(height: 10),
            _SummaryRow(
              label: 'Subtotal',
              value: '\$${total.toStringAsFixed(2)}',
            ),
            const Divider(height: 28),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xff146C43),
                borderRadius: BorderRadius.circular(16),
              ),
              child: _SummaryRow(
                label: 'Total',
                value: '\$${total.toStringAsFixed(2)}',
                bold: true,
                light: true,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: onCheckout,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      const Color(0xff146C43),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(15),
                  ),
                ),
                icon: const Icon(
                  Icons.payment_outlined,
                ),
                label: const Text(
                  'Continuar al pago',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onContinueShopping,
              icon: const Icon(
                Icons.storefront_outlined,
              ),
              label: const Text(
                'Seguir comprando',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  final VoidCallback onContinueShopping;

  const _EmptyCart({
    super.key,
    required this.onContinueShopping,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: const Color(0xffE8F4ED),
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Icon(
                Icons.shopping_cart_outlined,
                size: 52,
                color: Color(0xff146C43),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'El carrito está vacío',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Agrega medicamentos desde el catálogo para continuar.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xff6B7280),
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onContinueShopping,
              icon: const Icon(
                Icons.storefront_outlined,
              ),
              label: const Text(
                'Ver medicamentos',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final bool light;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.light = false,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        light ? Colors.white : const Color(0xff1F2937);

    final style = TextStyle(
      color: color,
      fontSize: bold ? 21 : 16,
      fontWeight:
          bold ? FontWeight.w800 : FontWeight.w500,
    );

    return Row(
      mainAxisAlignment:
          MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}
