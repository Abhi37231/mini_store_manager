import 'package:flutter/material.dart';
import '../../models/cart_item.dart';
import '../../models/customer.dart';
import '../../models/product.dart';
import '../../models/sale_transaction.dart';
import '../../services/billing_service.dart';
import '../../services/customer_service.dart';
import '../../services/product_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleek_bill_receipt.dart';

/// Point-of-Sale billing screen:
/// - Inline Rate (price) & GST editing per customer item.
/// - Bill-level Discount (₹), Tax/GST (%), and Paid/Unpaid status.
/// - Sleek Bill receipt preview on completion.
class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final _productService = ProductService();
  final _billingService = BillingService();
  final _customerService = CustomerService();
  final _searchController = TextEditingController();
  final _customerController = TextEditingController(text: 'Walk-in Customer');
  final _customerPhoneController = TextEditingController();
  final _discountController = TextEditingController(text: '0');
  final _billTaxController = TextEditingController(text: '0');
  final Map<String, CartItem> _cart = {};

  String _searchQuery = '';
  String _selectedCategory = 'All';
  int _mobileViewIndex = 0; // 0 = Add Items, 1 = Current Bill
  bool _isPaid = true;
  String _paymentMethod = 'Cash';
  bool _isCheckingOut = false;

  @override
  void dispose() {
    _searchController.dispose();
    _customerController.dispose();
    _customerPhoneController.dispose();
    _discountController.dispose();
    _billTaxController.dispose();
    super.dispose();
  }

  int get _cartLineCount => _cart.length;

  double get _subtotal =>
      _cart.values.fold<double>(0.0, (sum, item) => sum + item.baseAmount);

  double get _discountAmount {
    final parsed = double.tryParse(_discountController.text.trim()) ?? 0.0;
    return parsed.clamp(0.0, _subtotal);
  }

  double get _billTaxPercent {
    final parsed = double.tryParse(_billTaxController.text.trim()) ?? 0.0;
    return parsed < 0 ? 0.0 : parsed;
  }

  double get _itemTaxTotal =>
      _cart.values.fold<double>(0.0, (sum, item) => sum + item.taxAmount);

  double get _billTaxTotal {
    if (_billTaxPercent <= 0) return 0.0;
    final taxableBase = (_subtotal - _discountAmount).clamp(0.0, double.infinity);
    return taxableBase * (_billTaxPercent / 100.0);
  }

  double get _grandTotal =>
      (_subtotal - _discountAmount + _itemTaxTotal + _billTaxTotal).clamp(
        0.0,
        double.infinity,
      );

  void _addToCart(Product product) {
    if (product.quantity <= 0) {
      _showMessage('${product.name} is out of stock.', isError: true);
      return;
    }

    final existing = _cart[product.id];
    final currentQty = existing?.quantity ?? 0.0;
    final step = product.quantity < 1.0 && currentQty == 0.0
        ? product.quantity
        : 1.0;
    final nextQty = double.parse((currentQty + step).toStringAsFixed(3));

    if (nextQty > product.quantity + 1e-9) {
      _showMessage(
        'Cannot add more. Only ${Formatters.quantity(product.quantity)} ${product.unit} available.',
        isError: true,
      );
      return;
    }

    setState(() {
      _cart[product.id] = CartItem(
        product: product,
        quantity: nextQty,
        unitPrice: existing?.unitPrice,
        taxPercent: existing?.taxPercent ?? 0.0,
      );
    });
  }

  void _updateCartQty(String productId, double newQty, Product product) {
    if (newQty <= 0) {
      setState(() => _cart.remove(productId));
      return;
    }
    if (newQty > product.quantity + 1e-9) {
      _showMessage(
        'Only ${Formatters.quantity(product.quantity)} ${product.unit} available in stock.',
        isError: true,
      );
      return;
    }
    final cleanQty = double.parse(newQty.toStringAsFixed(3));
    final existing = _cart[productId];
    setState(() {
      _cart[productId] = CartItem(
        product: product,
        quantity: cleanQty,
        unitPrice: existing?.unitPrice,
        taxPercent: existing?.taxPercent ?? 0.0,
      );
    });
  }

  void _updateCartRateAndTax(
    String productId,
    double newUnitPrice,
    double newTaxPercent,
  ) {
    final existing = _cart[productId];
    if (existing == null || newUnitPrice <= 0) return;
    setState(() {
      _cart[productId] = existing.copyWith(
        unitPrice: newUnitPrice,
        taxPercent: newTaxPercent,
      );
    });
  }

  Future<void> _showCustomQuantityDialog(
    Product product,
    double currentQty,
  ) async {
    final controller = TextEditingController(
      text: Formatters.quantity(currentQty > 0 ? currentQty : 1.0),
    );
    final formKey = GlobalKey<FormState>();
    const presets = [0.25, 0.5, 1.0, 2.0, 5.0];
    final existingUnitPrice = _cart[product.id]?.unitPrice ?? product.price;

    final enteredQty = await showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final parsed = double.tryParse(controller.text.trim()) ?? 0.0;
          final previewTotal = parsed > 0 ? parsed * existingUnitPrice : 0.0;

          return AlertDialog(
            title: Text('Quantity for ${product.name}'),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rate: ${Formatters.currency(existingUnitPrice)} / ${product.unit}  •  Avail: ${Formatters.quantity(product.quantity)} ${product.unit}',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Quantity (${product.unit})',
                      hintText: 'e.g. 0.5, 1.5, 2',
                    ),
                    validator: (value) {
                      final val = double.tryParse(value?.trim() ?? '');
                      if (val == null || val <= 0) {
                        return 'Enter a quantity greater than 0';
                      }
                      if (val > product.quantity + 1e-9) {
                        return 'Max available: ${Formatters.quantity(product.quantity)} ${product.unit}';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: presets.map((preset) {
                      final enabled = preset <= product.quantity + 1e-9;
                      return ActionChip(
                        label: Text(
                          '${Formatters.quantity(preset)} ${product.unit}',
                        ),
                        onPressed: enabled
                            ? () {
                                controller.text = Formatters.quantity(preset);
                                setDialogState(() {});
                              }
                            : null,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Base Amount: ${Formatters.currency(previewTotal)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(
                      context,
                      double.parse(controller.text.trim()),
                    );
                  }
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );

    if (enteredQty != null) {
      _updateCartQty(product.id, enteredQty, product);
    }
  }

  Future<void> _showCustomRateAndTaxDialog(CartItem item) async {
    final rateController = TextEditingController(
      text: item.unitPrice.toStringAsFixed(2),
    );
    double selectedGst = item.taxPercent;
    const gstOptions = [0.0, 3.0, 5.0, 12.0, 18.0];
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<(double, double)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final parsedRate = double.tryParse(rateController.text.trim()) ?? 0.0;
          final base = parsedRate > 0 ? parsedRate * item.quantity : 0.0;
          final tax = base * (selectedGst / 100.0);
          final total = base + tax;

          return AlertDialog(
            title: Text('Rate & Tax: ${item.product.name}'),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Catalog Rate: ${Formatters.currency(item.product.price)} / ${item.product.unit}',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: rateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Customer Rate (₹ / ${item.product.unit})',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded),
                    ),
                    validator: (value) {
                      final val = double.tryParse(value?.trim() ?? '');
                      if (val == null || val <= 0) {
                        return 'Enter a valid rate > 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Item Tax / GST',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: gstOptions.map((rate) {
                      return ChoiceChip(
                        label: Text('${Formatters.quantity(rate)}%'),
                        selected: (selectedGst - rate).abs() < 0.01,
                        onSelected: (_) {
                          setDialogState(() => selectedGst = rate);
                        },
                      );
                    }).toList(),
                  ),
                  if ((parsedRate - item.product.price).abs() > 0.001)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          rateController.text = item.product.price
                              .toStringAsFixed(2);
                          setDialogState(() {});
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Reset to Catalog Rate'),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Amount (${Formatters.quantity(item.quantity)} ${item.product.unit}): ${Formatters.currency(total)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(context, (
                      double.parse(rateController.text.trim()),
                      selectedGst,
                    ));
                  }
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null) {
      _updateCartRateAndTax(item.product.id, result.$1, result.$2);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.errorColor : AppTheme.successColor,
      ),
    );
  }

  Future<Customer?> _showQuickAddCustomerDialog({String initialName = ''}) async {
    final nameController = TextEditingController(text: initialName.trim());
    final phoneController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String? errorText;
    bool isSaving = false;

    return showDialog<Customer>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add New Customer'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  autofocus: initialName.trim().isEmpty,
                  onChanged: (_) {
                    if (errorText != null) {
                      setDialogState(() => errorText = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Customer Name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  autofocus: initialName.trim().isNotEmpty,
                  onChanged: (_) {
                    if (errorText != null) {
                      setDialogState(() => errorText = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Mobile number is required';
                    }
                    return null;
                  },
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errorText!,
                    style: const TextStyle(
                      color: AppTheme.errorColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        isSaving = true;
                        errorText = null;
                      });
                      try {
                        final created = await _customerService.addCustomer(
                          name: nameController.text,
                          phone: phoneController.text,
                        );
                        if (context.mounted) Navigator.pop(context, created);
                      } catch (e) {
                        setDialogState(() {
                          isSaving = false;
                          errorText = e.toString().replaceFirst(
                            'Exception: ',
                            '',
                          );
                        });
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save & Select'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickSavedCustomer() async {
    final searchController = TextEditingController();
    String query = '';

    final chosen = await showDialog<Customer>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Select Customer'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: searchController,
                  autofocus: true,
                  onChanged: (val) {
                    setDialogState(() => query = val.trim().toLowerCase());
                  },
                  decoration: InputDecoration(
                    hintText: 'Search by name or mobile...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              searchController.clear();
                              setDialogState(() => query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: StreamBuilder<List<Customer>>(
                    stream: _customerService.watchCustomers(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final all = snapshot.data ?? [];
                      final filtered = all.where((c) {
                        if (query.isEmpty) return true;
                        return c.name.toLowerCase().contains(query) ||
                            c.phone.toLowerCase().contains(query);
                      }).toList();

                      if (filtered.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.person_search_outlined,
                                  size: 44,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  query.isEmpty
                                      ? 'No saved customers yet'
                                      : 'No customer found for "${searchController.text.trim()}"',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey.shade700),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final customer = filtered[index];
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              child: Text(
                                customer.name.isNotEmpty
                                    ? customer.name[0].toUpperCase()
                                    : '?',
                              ),
                            ),
                            title: Text(
                              customer.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              customer.phone.isNotEmpty
                                  ? customer.phone
                                  : 'No mobile',
                            ),
                            onTap: () => Navigator.pop(dialogContext, customer),
                          );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final created = await _showQuickAddCustomerDialog(
                      initialName: searchController.text.trim(),
                    );
                    if (created != null && dialogContext.mounted) {
                      Navigator.pop(dialogContext, created);
                    }
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: Text(
                    query.isEmpty
                        ? 'Add New Customer'
                        : 'Add "${searchController.text.trim()}"',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  const Customer(
                    id: '',
                    name: 'Walk-in Customer',
                    phone: '',
                  ),
                );
              },
              child: const Text('Walk-in'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );

    if (chosen != null) {
      setState(() {
        _customerController.text = chosen.name;
        _customerPhoneController.text = chosen.phone;
      });
    }
  }

  bool get _isWalkInCustomer {
    final name = _customerController.text.trim().toLowerCase();
    return name.isEmpty || name == 'walk-in customer';
  }

  Future<void> _completeSale() async {
    if (_cart.isEmpty || _isCheckingOut) return;

    if (!_isPaid && _isWalkInCustomer) {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Customer Required'),
          content: const Text(
            'A Walk-in Customer cannot have an unpaid bill. Please select/add a customer or mark the bill as Paid.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'pick_customer'),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Add / Select Customer'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'mark_paid'),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: const Text('Mark Paid'),
            ),
          ],
        ),
      );

      if (action == 'pick_customer') {
        await _pickSavedCustomer();
      } else if (action == 'mark_paid') {
        setState(() => _isPaid = true);
      }
      return;
    }

    setState(() => _isCheckingOut = true);

    try {
      final sale = await _billingService.completeSale(
        cartItems: _cart.values.toList(),
        customerName: _customerController.text,
        customerPhone: _customerPhoneController.text,
        discountAmount: _discountAmount,
        billTaxPercent: _billTaxPercent,
        isPaid: _isPaid,
        paymentMethod: _paymentMethod,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _customerController.text = 'Walk-in Customer';
        _customerPhoneController.clear();
        _discountController.text = '0';
        _billTaxController.text = '0';
        _isPaid = true;
        _paymentMethod = 'Cash';
        _mobileViewIndex = 0;
      });
      await _showReceiptDialog(sale);
    } catch (e) {
      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isCheckingOut = false);
      }
    }
  }

  Future<void> _showReceiptDialog(SaleTransaction sale) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SleekBillReceiptDialog(sale: sale),
    );
  }

  Widget _buildCatalogPane() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchController,
            onChanged: (value) {
              setState(() => _searchQuery = value.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: 'Search products to add to bill...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Product>>(
            stream: _productService.watchProducts(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load products',
                  subtitle: snapshot.error.toString(),
                );
              }

              final allProducts = snapshot.data ?? [];
              if (allProducts.isEmpty) {
                return const EmptyState(
                  icon: Icons.point_of_sale_outlined,
                  title: 'No products available',
                  subtitle: 'Add products first to start generating bills.',
                );
              }

              final categories = [
                'All',
                ...{for (final p in allProducts) p.category},
              ];
              final activeCategory = categories.contains(_selectedCategory)
                  ? _selectedCategory
                  : 'All';

              final filtered = allProducts.where((p) {
                final matchesCategory =
                    activeCategory == 'All' || p.category == activeCategory;
                if (!matchesCategory) return false;
                if (_searchQuery.isEmpty) return true;
                return p.name.toLowerCase().contains(_searchQuery) ||
                    p.category.toLowerCase().contains(_searchQuery);
              }).toList();

              return Column(
                children: [
                  SizedBox(
                    height: 46,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cat = categories[index];
                        return FilterChip(
                          label: Text(cat),
                          selected: activeCategory == cat,
                          onSelected: (_) {
                            setState(() => _selectedCategory = cat);
                          },
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? const EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No matching products',
                            subtitle: 'Try another search term or category.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final product = filtered[index];
                              final cartItem = _cart[product.id];
                              final inCartQty = cartItem?.quantity ?? 0.0;

                              return Card(
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  title: Text(
                                    product.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    product.isOutOfStock
                                        ? 'Out of stock'
                                        : '${Formatters.currency(product.price)} / ${product.unit} • Avail: ${Formatters.quantity(product.quantity)} ${product.unit}',
                                    style: TextStyle(
                                      color: product.isOutOfStock
                                          ? AppTheme.errorColor
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                  trailing: inCartQty > 0
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              onPressed: () => _updateCartQty(
                                                product.id,
                                                inCartQty - 1,
                                                product,
                                              ),
                                              icon: const Icon(
                                                Icons
                                                    .remove_circle_outline_rounded,
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () =>
                                                  _showCustomQuantityDialog(
                                                    product,
                                                    inCartQty,
                                                  ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  Formatters.quantity(
                                                    inCartQty,
                                                  ),
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                    color: Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              onPressed: () =>
                                                  _addToCart(product),
                                              icon: const Icon(
                                                Icons
                                                    .add_circle_outline_rounded,
                                              ),
                                            ),
                                          ],
                                        )
                                      : ElevatedButton.icon(
                                          onPressed: product.isOutOfStock
                                              ? null
                                              : () => _addToCart(product),
                                          icon: const Icon(
                                            Icons.add_shopping_cart_rounded,
                                            size: 18,
                                          ),
                                          label: const Text('Add'),
                                        ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// Shared Invoice / Bill panel used in both Desktop right-pane and Mobile "Current Bill" page.
  Widget _buildInvoicePane({EdgeInsets margin = EdgeInsets.zero}) {
    final items = _cart.values.toList();

    return Card(
      margin: margin,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Invoice / Bill ($_cartLineCount item${_cartLineCount == 1 ? '' : 's'})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      Formatters.dateTime(DateTime.now()),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChoiceChip(
                      label: Text(_isPaid ? 'Paid' : 'Unpaid'),
                      selected: _isPaid,
                      onSelected: (val) => setState(() => _isPaid = val),
                    ),
                    if (items.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Clear Bill',
                        onPressed: () => setState(() => _cart.clear()),
                        icon: const Icon(Icons.delete_sweep_outlined),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: _pickSavedCustomer,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.12),
                      child: Icon(
                        Icons.person_outline_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _customerController.text.trim().isEmpty
                                ? 'Walk-in Customer'
                                : _customerController.text.trim(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            _customerPhoneController.text.trim().isNotEmpty
                                ? _customerPhoneController.text.trim()
                                : 'Tap to search or add customer',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.person_search_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
            if (_isPaid) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Payment Method:',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  ChoiceChip(
                    avatar: const Icon(Icons.payments_outlined, size: 17),
                    label: const Text('Cash'),
                    selected: _paymentMethod == 'Cash',
                    onSelected: (_) => setState(() => _paymentMethod = 'Cash'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    avatar: const Icon(Icons.qr_code_2_rounded, size: 17),
                    label: const Text('Online'),
                    selected: _paymentMethod == 'Online',
                    onSelected: (_) => setState(() => _paymentMethod = 'Online'),
                  ),
                ],
              ),
            ] else if (_isWalkInCustomer) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.warningColor.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppTheme.warningColor,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Select or add a customer above to save an unpaid bill, or switch to Paid.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Bill is empty',
                      subtitle:
                          'Add products from Add Items to start creating a bill.',
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.product.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  InkWell(
                                    onTap: () =>
                                        _showCustomRateAndTaxDialog(item),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${Formatters.currency(item.unitPrice)}/${item.product.unit}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: item.hasCustomPrice
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                              color: item.hasCustomPrice
                                                  ? AppTheme.warningColor
                                                  : Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                            ),
                                          ),
                                          if (item.taxPercent > 0) ...[
                                            const SizedBox(width: 4),
                                            Text(
                                              '+${Formatters.quantity(item.taxPercent)}% GST',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade700,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.edit_outlined,
                                            size: 13,
                                            color: item.hasCustomPrice
                                                ? AppTheme.warningColor
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _updateCartQty(
                                item.product.id,
                                item.quantity - 1,
                                item.product,
                              ),
                              icon: const Icon(
                                Icons.remove_circle_outline_rounded,
                              ),
                            ),
                            InkWell(
                              onTap: () => _showCustomQuantityDialog(
                                item.product,
                                item.quantity,
                              ),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${Formatters.quantity(item.quantity)} ${item.product.unit}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _updateCartQty(
                                item.product.id,
                                item.quantity + 1,
                                item.product,
                              ),
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                              ),
                            ),
                            InkWell(
                              onTap: () => _showCustomRateAndTaxDialog(item),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: Text(
                                  Formatters.currency(item.lineTotal),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _discountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Discount (₹)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _billTaxController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Extra GST (%)',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal'),
                Text(Formatters.currency(_subtotal)),
              ],
            ),
            if (_discountAmount > 0) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Discount'),
                  Text(
                    '-${Formatters.currency(_discountAmount)}',
                    style: const TextStyle(color: AppTheme.successColor),
                  ),
                ],
              ),
            ],
            if (_itemTaxTotal + _billTaxTotal > 0) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total Tax / GST'),
                  Text(Formatters.currency(_itemTaxTotal + _billTaxTotal)),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Grand Total',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  Formatters.currency(_grandTotal),
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: items.isEmpty || _isCheckingOut ? null : _completeSale,
              icon: _isCheckingOut
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Complete Sale & Generate Bill'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 800;

        if (isWide) {
          return Row(
            children: [
              Expanded(flex: 6, child: _buildCatalogPane()),
              Expanded(
                flex: 5,
                child: _buildInvoicePane(
                  margin: const EdgeInsets.fromLTRB(0, 12, 16, 16),
                ),
              ),
            ],
          );
        }

        // Mobile app layout: Segmented POS workspace ("Add Items" | "Current Bill")
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: SegmentedButton<int>(
                segments: [
                  const ButtonSegment<int>(
                    value: 0,
                    icon: Icon(Icons.add_shopping_cart_rounded),
                    label: Text('Add Items'),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: Text('Current Bill ($_cartLineCount)'),
                  ),
                ],
                selected: {_mobileViewIndex},
                onSelectionChanged: (selection) {
                  setState(() => _mobileViewIndex = selection.first);
                },
              ),
            ),
            Expanded(
              child: _mobileViewIndex == 0
                  ? Column(
                      children: [
                        Expanded(child: _buildCatalogPane()),
                        if (_cart.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border(
                                top: BorderSide(color: Colors.grey.shade200),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$_cartLineCount item${_cartLineCount == 1 ? '' : 's'} added',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      Text(
                                        Formatters.currency(_grandTotal),
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    setState(() => _mobileViewIndex = 1);
                                  },
                                  icon: const Icon(Icons.receipt_long_rounded),
                                  label: const Text('Go to Bill'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    )
                  : _buildInvoicePane(
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    ),
            ),
          ],
        );
      },
    );
  }
}
