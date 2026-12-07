import 'package:flutter/material.dart';
import '../../models/sale_transaction.dart';
import '../../services/billing_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';

/// Modal sheet for editing an existing bill's customer info, payment status, quantities, and prices.
class EditSaleSheet extends StatefulWidget {
  final SaleTransaction sale;

  const EditSaleSheet({super.key, required this.sale});

  @override
  State<EditSaleSheet> createState() => _EditSaleSheetState();
}

class _EditSaleSheetState extends State<EditSaleSheet> {
  final _billingService = BillingService();
  late final TextEditingController _customerController;
  late final TextEditingController _phoneController;
  late List<SaleItem> _items;
  late bool _isPaid;
  late String _paymentMethod;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _customerController = TextEditingController(text: widget.sale.customerName);
    _phoneController = TextEditingController(text: widget.sale.customerPhone);
    _items = List<SaleItem>.from(widget.sale.items);
    _isPaid = widget.sale.isPaid;
    _paymentMethod = widget.sale.paymentMethod;
  }

  @override
  void dispose() {
    _customerController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  double get _total => _items.fold<double>(0.0, (sum, i) => sum + i.lineTotal);

  Future<void> _editItemQtyAndPrice(int index) async {
    final item = _items[index];
    final qtyController = TextEditingController(
      text: Formatters.quantity(item.quantity),
    );
    final priceController = TextEditingController(
      text: item.unitPrice.toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();

    final updated = await showDialog<SaleItem>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit ${item.name}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: qtyController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Quantity (${item.unit})',
                ),
                validator: (value) {
                  final val = double.tryParse(value?.trim() ?? '');
                  if (val == null || val <= 0) {
                    return 'Enter quantity > 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Unit Price (₹ / ${item.unit})',
                ),
                validator: (value) {
                  final val = double.tryParse(value?.trim() ?? '');
                  if (val == null || val <= 0) {
                    return 'Enter valid price > 0';
                  }
                  return null;
                },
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
              if (!formKey.currentState!.validate()) return;
              final newQty = double.parse(
                double.parse(qtyController.text.trim()).toStringAsFixed(3),
              );
              final newPrice = double.parse(priceController.text.trim());
              Navigator.pop(
                context,
                SaleItem(
                  productId: item.productId,
                  name: item.name,
                  unit: item.unit,
                  originalPrice: item.originalPrice,
                  unitPrice: newPrice,
                  quantity: newQty,
                  taxPercent: item.taxPercent,
                  taxAmount: (newQty * newPrice) * (item.taxPercent / 100),
                  lineTotal: (newQty * newPrice) * (1 + item.taxPercent / 100),
                ),
              );
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (updated != null) {
      setState(() => _items[index] = updated);
    }
  }

  Future<void> _saveChanges() async {
    if (_items.isEmpty || _isSaving) return;

    final name = _customerController.text.trim().toLowerCase();
    if (!_isPaid && (name.isEmpty || name == 'walk-in customer')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a customer name (not Walk-in Customer) to save as Unpaid.',
          ),
          backgroundColor: AppTheme.errorColor,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _billingService.updateSale(
        originalSale: widget.sale,
        customerName: _customerController.text,
        customerPhone: _phoneController.text,
        updatedItems: _items,
        isPaid: _isPaid,
        paymentMethod: _paymentMethod,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Edit ${widget.sale.billNumber}',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChoiceChip(
                    label: Text(_isPaid ? 'Paid' : 'Unpaid'),
                    selected: _isPaid,
                    onSelected: (val) => setState(() => _isPaid = val),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isPaid) ...[
            Row(
              children: [
                const Text(
                  'Payment: ',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Cash'),
                  selected: _paymentMethod == 'Cash',
                  onSelected: (_) => setState(() => _paymentMethod = 'Cash'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Online'),
                  selected: _paymentMethod == 'Online',
                  onSelected: (_) => setState(() => _paymentMethod = 'Online'),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customerController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Customer Name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile No.',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _items.length,
              separatorBuilder: (_, _) => const Divider(height: 10),
              itemBuilder: (context, index) {
                final item = _items[index];
                return Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _editItemQtyAndPrice(index),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${Formatters.quantity(item.quantity)} ${item.unit} × ${Formatters.currency(item.unitPrice)}  ✎',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      Formatters.currency(item.lineTotal),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (_items.length > 1)
                      IconButton(
                        tooltip: 'Remove item',
                        onPressed: () {
                          setState(() => _items.removeAt(index));
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppTheme.errorColor,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Updated Total',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              Text(
                Formatters.currency(_total),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isSaving ? null : _saveChanges,
            child: _isSaving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save Changes'),
          ),
        ],
      ),
    );
  }
}
