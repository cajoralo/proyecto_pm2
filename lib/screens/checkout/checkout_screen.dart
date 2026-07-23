import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/app_dependencies.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _identificationController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _cardNumberController = TextEditingController();
  final _cardHolderController = TextEditingController();
  final _expiryController = TextEditingController();
  final _cvvController = TextEditingController();

  String _paymentMethod = 'CARD';
  bool _isLoading = false;
  bool _hideCvv = true;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();

    final user = _supabase.auth.currentUser;

    _nameController.text =
        user?.userMetadata?['full_name']?.toString() ?? '';
    _emailController.text = user?.email ?? '';
    _phoneController.text =
        user?.userMetadata?['phone']?.toString() ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _identificationController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cardNumberController.dispose();
    _cardHolderController.dispose();
    _expiryController.dispose();
    _cvvController.dispose();
    super.dispose();
  }

  String _onlyDigits(String value) =>
      value.replaceAll(RegExp(r'\D'), '');

  String? _validateCardNumber(String? value) {
    if (_paymentMethod != 'CARD') return null;

    final digits = _onlyDigits(value ?? '');

    if (digits.length < 15 || digits.length > 16) {
      return 'Ingresa entre 15 y 16 dígitos';
    }

    return null;
  }

  String? _validateExpiry(String? value) {
    if (_paymentMethod != 'CARD') return null;

    final text = value?.trim() ?? '';

    if (!RegExp(r'^\d{2}/\d{2}$').hasMatch(text)) {
      return 'Usa el formato MM/AA';
    }

    final parts = text.split('/');
    final month = int.tryParse(parts[0]) ?? 0;
    final year = int.tryParse(parts[1]) ?? -1;
    final now = DateTime.now();
    final currentYear = now.year % 100;

    if (month < 1 || month > 12) {
      return 'Mes inválido';
    }

    if (year < currentYear ||
        (year == currentYear && month < now.month)) {
      return 'La tarjeta está vencida';
    }

    return null;
  }

  String? _validateCvv(String? value) {
    if (_paymentMethod != 'CARD') return null;

    final digits = _onlyDigits(value ?? '');

    if (digits.length < 3 || digits.length > 4) {
      return 'CVV inválido';
    }

    return null;
  }

  Future<void> _confirmPurchase() async {
    if (_isLoading) return;

    if (cartService.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El carrito está vacío.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final user = _supabase.auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes iniciar sesión para comprar.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final prescriptionProducts = cartService.items
        .where((item) => item.product.requiresPrescription)
        .toList();

    if (prescriptionProducts.isNotEmpty) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Medicamentos con receta'),
            content: const Text(
              'El carrito contiene medicamentos que requieren receta. '
              'La farmacia deberá verificarla antes de entregar el pedido.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continuar'),
              ),
            ],
          );
        },
      );

      if (accepted != true || !mounted) return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final items = cartService.items
          .map(
            (item) => {
              'product_id': item.product.id,
              'quantity': item.quantity,
            },
          )
          .toList();

      final cardDigits = _onlyDigits(_cardNumberController.text);

      final cardLastFour =
          _paymentMethod == 'CARD' && cardDigits.length >= 4
              ? cardDigits.substring(cardDigits.length - 4)
              : null;

      final response = await _supabase.rpc(
        'create_customer_purchase',
        params: {
          'p_full_name': _nameController.text.trim(),
          'p_identification':
              _identificationController.text.trim(),
          'p_email': _emailController.text.trim(),
          'p_phone': _phoneController.text.trim(),
          'p_address': _addressController.text.trim(),
          'p_payment_method': _paymentMethod,
          'p_card_last_four': cardLastFour,
          'p_items': items,
        },
      );

      final result = Map<String, dynamic>.from(response as Map);

      final invoiceNumber =
          result['invoice_number']?.toString() ?? 'Sin número';

      final total =
          (result['total'] as num?)?.toDouble() ?? cartService.total;

      cartService.clear();

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(
              Icons.check_circle,
              size: 64,
              color: Colors.green,
            ),
            title: const Text('Compra realizada'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Factura: $invoiceNumber'),
                const SizedBox(height: 8),
                Text(
                  'Total: \$${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _paymentMethod == 'TRANSFER'
                      ? 'Realiza la transferencia y conserva el comprobante.'
                      : _paymentMethod == 'CASH'
                          ? 'El pago se realizará al momento de la entrega.'
                          : 'La compra fue registrada correctamente.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Aceptar'),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      Navigator.of(context).popUntil((route) => route.isFirst);
    } on PostgrestException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: Colors.red,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo completar la compra: $error',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xffFAFCFB),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xffD8E2DD),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xffD8E2DD),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xff146C43),
          width: 1.7,
        ),
      ),
    );
  }

  Widget _customerSection() {
    return _CheckoutSection(
      icon: Icons.person_outline,
      title: 'Datos del cliente',
      subtitle: 'Información para la factura y la entrega',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns = constraints.maxWidth >= 650;

          final nameField = TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: _fieldDecoration(
              label: 'Nombre completo',
              icon: Icons.person_outline,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Ingresa tu nombre completo';
              }
              return null;
            },
          );

          final identificationField = TextFormField(
            controller: _identificationController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            decoration: _fieldDecoration(
              label: 'Cédula',
              icon: Icons.badge_outlined,
              hint: 'Máximo 10 dígitos',
            ),
            validator: (value) {
              final digits = _onlyDigits(value ?? '');

              if (digits.isEmpty) {
                return 'Ingresa la cédula';
              }

              if (digits.length != 10) {
                return 'La cédula debe tener 10 dígitos';
              }

              return null;
            },
          );

          final emailField = TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: _fieldDecoration(
              label: 'Correo electrónico',
              icon: Icons.email_outlined,
            ),
            validator: (value) {
              final email = value?.trim() ?? '';

              if (email.isEmpty) {
                return 'Ingresa tu correo';
              }

              if (!email.contains('@') || !email.contains('.')) {
                return 'Ingresa un correo válido';
              }

              return null;
            },
          );

          final phoneField = TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            decoration: _fieldDecoration(
              label: 'Teléfono',
              icon: Icons.phone_outlined,
              hint: 'Máximo 10 dígitos',
            ),
            validator: (value) {
              final digits = _onlyDigits(value ?? '');

              if (digits.isEmpty) {
                return 'Ingresa tu teléfono';
              }

              if (digits.length != 10) {
                return 'El teléfono debe tener 10 dígitos';
              }

              return null;
            },
          );

          final addressField = TextFormField(
            controller: _addressController,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 3,
            decoration: _fieldDecoration(
              label: 'Dirección de entrega',
              icon: Icons.location_on_outlined,
              hint: 'Ciudad, sector, calle principal y referencia',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Ingresa la dirección de entrega';
              }

              return null;
            },
          );

          if (!twoColumns) {
            return Column(
              children: [
                nameField,
                const SizedBox(height: 14),
                identificationField,
                const SizedBox(height: 14),
                emailField,
                const SizedBox(height: 14),
                phoneField,
                const SizedBox(height: 14),
                addressField,
              ],
            );
          }

          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: nameField),
                  const SizedBox(width: 14),
                  Expanded(child: identificationField),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: emailField),
                  const SizedBox(width: 14),
                  Expanded(child: phoneField),
                ],
              ),
              const SizedBox(height: 14),
              addressField,
            ],
          );
        },
      ),
    );
  }

  Widget _paymentSection() {
    return _CheckoutSection(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Método de pago',
      subtitle: 'Selecciona cómo deseas pagar tu pedido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            value: _paymentMethod,
            decoration: _fieldDecoration(
              label: 'Forma de pago',
              icon: Icons.payment_outlined,
            ),
            items: const [
              DropdownMenuItem(
                value: 'CARD',
                child: Text('Tarjeta de crédito o débito'),
              ),
              DropdownMenuItem(
                value: 'TRANSFER',
                child: Text('Transferencia bancaria'),
              ),
              DropdownMenuItem(
                value: 'CASH',
                child: Text('Efectivo contra entrega'),
              ),
            ],
            onChanged: _isLoading
                ? null
                : (value) {
                    if (value != null) {
                      setState(() {
                        _paymentMethod = value;
                      });
                    }
                  },
          ),
          if (_paymentMethod == 'CARD') ...[
            const SizedBox(height: 18),
            const Text(
              'Tarjetas aceptadas',
              style: TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xffFAFCFB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xffD8E2DD),
                ),
              ),
              child: const Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  _CardLogo(
                    assetPath: 'assets/images/visa.jpg',
                    label: 'Visa',
                  ),
                  _CardLogo(
                    assetPath: 'assets/images/mastercard.png',
                    label: 'Mastercard',
                  ),
                  _CardLogo(
                    assetPath: 'assets/images/amex.png',
                    label: 'American Express',
                  ),
                  _CardLogo(
                    assetPath: 'assets/images/diners.png',
                    label: 'Diners Club',
                  ),
                  _CardLogo(
                    assetPath: 'assets/images/discover.png',
                    label: 'Discover',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _cardHolderController,
              textCapitalization: TextCapitalization.characters,
              decoration: _fieldDecoration(
                label: 'Nombre del titular',
                icon: Icons.badge_outlined,
              ),
              validator: (value) {
                if (_paymentMethod == 'CARD' &&
                    (value == null || value.trim().isEmpty)) {
                  return 'Ingresa el nombre del titular';
                }

                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _cardNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: const [
                _CardNumberFormatter(),
              ],
              decoration: _fieldDecoration(
                label: 'Número de tarjeta',
                icon: Icons.credit_card,
                hint: '0000 0000 0000 0000',
              ),
              validator: _validateCardNumber,
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final row = constraints.maxWidth >= 450;

                final expiry = TextFormField(
                  controller: _expiryController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    _ExpiryDateFormatter(),
                    LengthLimitingTextInputFormatter(5),
                  ],
                  decoration: _fieldDecoration(
                    label: 'Vencimiento',
                    icon: Icons.calendar_month_outlined,
                    hint: 'MM/AA',
                  ),
                  validator: _validateExpiry,
                );

                final cvv = TextFormField(
                  controller: _cvvController,
                  keyboardType: TextInputType.number,
                  obscureText: _hideCvv,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: _fieldDecoration(
                    label: 'CVV',
                    icon: Icons.lock_outline,
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          _hideCvv = !_hideCvv;
                        });
                      },
                      icon: Icon(
                        _hideCvv
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: _validateCvv,
                );

                if (!row) {
                  return Column(
                    children: [
                      expiry,
                      const SizedBox(height: 14),
                      cvv,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: expiry),
                    const SizedBox(width: 14),
                    Expanded(child: cvv),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            const _InformationNotice(
              icon: Icons.security_outlined,
              text:
                  'Por seguridad, FarmaServices no guarda el número completo de la tarjeta ni el CVV.',
              backgroundColor: Color(0xffEFF7F3),
              iconColor: Color(0xff146C43),
            ),
          ],
          if (_paymentMethod == 'TRANSFER') ...[
            const SizedBox(height: 18),
            const _InformationNotice(
              icon: Icons.info_outline,
              text:
                  'Realiza la transferencia a una de las siguientes cuentas. Conserva el comprobante para la validación del pedido.',
              backgroundColor: Color(0xffEEF5FF),
              iconColor: Color(0xff1E5AA8),
            ),
            const SizedBox(height: 14),
            const _BankAccountCard(
              bank: 'Banco Pichincha',
              logo: 'assets/images/banks/pichincha.png',
              accountNumber: '2214682536',
              accountHolder: 'FarmaServices S.A.',
            ),
            const SizedBox(height: 10),
            const _BankAccountCard(
              bank: 'Banco Guayaquil',
              logo: 'assets/images/banks/guayaquil.png',
              accountNumber: '0018965734',
              accountHolder: 'FarmaServices S.A.',
            ),
            const SizedBox(height: 10),
            const _BankAccountCard(
              bank: 'Banco del Pacífico',
              logo: 'assets/images/banks/pacifico.png',
              accountNumber: '1236412364',
              accountHolder: 'FarmaServices S.A.',
            ),
          ],
          if (_paymentMethod == 'CASH') ...[
            const SizedBox(height: 18),
            const _InformationNotice(
              icon: Icons.payments_outlined,
              text:
                  'Pagarás al momento de recibir el pedido. Procura tener el valor exacto y verifica los productos antes de entregar el dinero.',
              backgroundColor: Color(0xffFFF7E8),
              iconColor: Color(0xffB76A00),
            ),
          ],
        ],
      ),
    );
  }

  Widget _orderSummary() {
    return _CheckoutSection(
      icon: Icons.shopping_bag_outlined,
      title: 'Resumen del pedido',
      subtitle: '${cartService.totalItems} productos en tu compra',
      child: Column(
        children: [
          ...cartService.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xffEFF7F3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.medication_outlined,
                      color: Color(0xff146C43),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item.quantity} × '
                          '\$${item.product.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: Color(0xff6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '\$${item.subtotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 28),
          _TotalRow(
            label: 'Productos',
            value: '${cartService.totalItems}',
          ),
          const SizedBox(height: 10),
          _TotalRow(
            label: 'Subtotal',
            value: '\$${cartService.total.toStringAsFixed(2)}',
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xff146C43),
              borderRadius: BorderRadius.circular(16),
            ),
            child: _TotalRow(
              label: 'Total',
              value: '\$${cartService.total.toStringAsFixed(2)}',
              emphasized: true,
              light: true,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed:
                  _isLoading ? null : _confirmPurchase,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xff146C43),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: _isLoading
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.lock_outline),
              label: Text(
                _isLoading
                    ? 'Procesando compra...'
                    : _paymentMethod == 'CARD'
                        ? 'Confirmar y pagar'
                        : 'Confirmar pedido',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 17,
                color: Color(0xff6B7280),
              ),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Compra segura y protegida',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xff6B7280),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPrescription = cartService.items.any(
      (item) => item.product.requiresPrescription,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Finalizar compra',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 980;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                18,
                22,
                18,
                30,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1250,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Completa tu pedido',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xff1F2937),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Revisa tus datos, selecciona el método de pago y confirma la compra.',
                        style: TextStyle(
                          fontSize: 15,
                          color: Color(0xff6B7280),
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (desktop)
                        Row(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 7,
                              child: Column(
                                children: [
                                  _customerSection(),
                                  const SizedBox(height: 18),
                                  _paymentSection(),
                                  if (hasPrescription) ...[
                                    const SizedBox(height: 18),
                                    const _InformationNotice(
                                      icon:
                                          Icons.warning_amber_rounded,
                                      text:
                                          'Este pedido contiene medicamentos con receta. La receta será verificada antes de la entrega.',
                                      backgroundColor:
                                          Color(0xffFFF7E8),
                                      iconColor:
                                          Color(0xffB76A00),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 22),
                            Expanded(
                              flex: 4,
                              child: _orderSummary(),
                            ),
                          ],
                        )
                      else
                        Column(
                          children: [
                            _customerSection(),
                            const SizedBox(height: 18),
                            _paymentSection(),
                            if (hasPrescription) ...[
                              const SizedBox(height: 18),
                              const _InformationNotice(
                                icon:
                                    Icons.warning_amber_rounded,
                                text:
                                    'Este pedido contiene medicamentos con receta. La receta será verificada antes de la entrega.',
                                backgroundColor:
                                    Color(0xffFFF7E8),
                                iconColor:
                                    Color(0xffB76A00),
                              ),
                            ],
                            const SizedBox(height: 18),
                            _orderSummary(),
                          ],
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
  }
}

class _CheckoutSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  const _CheckoutSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xffE8F4ED),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: const Color(0xff146C43),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xff6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          child,
        ],
      ),
    );
  }
}

class _CardLogo extends StatelessWidget {
  final String assetPath;
  final String label;

  const _CardLogo({
    required this.assetPath,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Container(
        width: 66,
        height: 44,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: Colors.black12,
          ),
        ),
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Icon(
              Icons.credit_card,
              size: 24,
            );
          },
        ),
      ),
    );
  }
}

class _InformationNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color backgroundColor;
  final Color iconColor;

  const _InformationNotice({
    required this.icon,
    required this.text,
    required this.backgroundColor,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: iconColor,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BankAccountCard extends StatelessWidget {
  final String bank;
  final String logo;
  final String accountNumber;
  final String accountHolder;

  const _BankAccountCard({
    required this.bank,
    required this.logo,
    required this.accountNumber,
    required this.accountHolder,
  });

  Future<void> _copyAccount(
    BuildContext context,
  ) async {
    await Clipboard.setData(
      ClipboardData(text: accountNumber),
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Cuenta $accountNumber copiada',
        ),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xffD8E2DD),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.black12,
              ),
            ),
            child: Image.asset(
              logo,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  bank,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Cuenta: $accountNumber',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  accountHolder,
                  style: const TextStyle(
                    color: Color(0xff6B7280),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar número de cuenta',
            onPressed: () => _copyAccount(context),
            icon: const Icon(
              Icons.copy_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardNumberFormatter extends TextInputFormatter {
  const _CardNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits =
        newValue.text.replaceAll(RegExp(r'\D'), '');

    final limited =
        digits.length > 16 ? digits.substring(0, 16) : digits;

    final buffer = StringBuffer();

    for (var index = 0; index < limited.length; index++) {
      if (index > 0 && index % 4 == 0) {
        buffer.write(' ');
      }

      buffer.write(limited[index]);
    }

    final formatted = buffer.toString();

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: formatted.length,
      ),
    );
  }
}

class _ExpiryDateFormatter extends TextInputFormatter {
  const _ExpiryDateFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits =
        newValue.text.replaceAll(RegExp(r'\D'), '');

    final limited =
        digits.length > 4 ? digits.substring(0, 4) : digits;

    final formatted = limited.length <= 2
        ? limited
        : '${limited.substring(0, 2)}/${limited.substring(2)}';

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: formatted.length,
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;
  final bool light;

  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasized = false,
    this.light = false,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        light ? Colors.white : const Color(0xff1F2937);

    final style = TextStyle(
      color: color,
      fontSize: emphasized ? 21 : 15,
      fontWeight:
          emphasized ? FontWeight.w800 : FontWeight.w500,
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
