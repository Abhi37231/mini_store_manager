import 'package:flutter/material.dart';
import '../../models/customer.dart';
import '../../models/sale_transaction.dart';
import '../../services/bill_pdf_service.dart';
import '../../services/billing_service.dart';
import '../../services/customer_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleek_bill_receipt.dart';

enum _CustomerFilter { all, pendingOnly }

class _CustomerSummary {
  final String key;
  final String? savedDocId;
  final String name;
  final String phone;
  final List<SaleTransaction> bills;

  _CustomerSummary({
    required this.key,
    this.savedDocId,
    required this.name,
    required this.phone,
    required this.bills,
  });

  List<SaleTransaction> get purchaseBills =>
      bills.where((b) => !b.isDuePayment).toList();

  List<SaleTransaction> get duePaymentBills =>
      bills.where((b) => b.isDuePayment).toList();

  double get totalSpent =>
      purchaseBills.fold<double>(0.0, (sum, b) => sum + b.totalAmount);

  double get totalPaid =>
      purchaseBills.fold<double>(0.0, (sum, b) => sum + b.paidAmount) +
      duePaymentBills.fold<double>(0.0, (sum, b) => sum + b.totalAmount);

  double get pendingAmount =>
      (totalSpent - totalPaid).clamp(0.0, double.infinity);

  List<SaleTransaction> get pendingBills =>
      purchaseBills.where((b) => !b.isPaid).toList();
}

/// Customers directory showing every customer's bill history and pending balances.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _customerService = CustomerService();
  final _billingService = BillingService();
  final _searchController = TextEditingController();
  String _searchQuery = '';
  _CustomerFilter _filter = _CustomerFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showCustomerFormDialog({_CustomerSummary? existing}) async {
    final isEditing = existing != null;
    final nameController = TextEditingController(text: existing?.name ?? '');
    final phoneController = TextEditingController(text: existing?.phone ?? '');
    final formKey = GlobalKey<FormState>();
    String? errorText;
    bool isSaving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEditing ? 'Edit Customer' : 'Add Customer'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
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
              onPressed: isSaving ? null : () => Navigator.pop(context, false),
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
                        if (isEditing) {
                          await _customerService.updateCustomer(
                            existingId: existing.savedDocId,
                            newName: nameController.text,
                            newPhone: phoneController.text,
                            linkedSaleIds: existing.bills
                                .map((b) => b.id)
                                .toList(),
                          );
                        } else {
                          await _customerService.addCustomer(
                            name: nameController.text,
                            phone: phoneController.text,
                          );
                        }
                        if (context.mounted) Navigator.pop(context, true);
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
                  : Text(isEditing ? 'Update' : 'Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Customer updated successfully!'
                : 'Customer added successfully!',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
    }
  }

  Future<void> _confirmDeleteCustomer(_CustomerSummary customer) async {
    bool unlinkSales = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Delete ${customer.name}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Remove this customer from your directory? Their bill totals remain saved in Sales History.',
              ),
              if (customer.bills.isNotEmpty) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: unlinkSales,
                  onChanged: (val) {
                    setDialogState(() => unlinkSales = val ?? true);
                  },
                  title: Text(
                    'Unlink from ${customer.bills.length} past bill${customer.bills.length == 1 ? '' : 's'}',
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.errorColor,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await _customerService.deleteCustomer(
          customerId: customer.savedDocId,
          linkedSaleIds: customer.bills.map((b) => b.id).toList(),
          unlinkSales: unlinkSales,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${customer.name} deleted.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not delete customer: $e'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  List<_CustomerSummary> _buildCustomerSummaries(
    List<Customer> savedCustomers,
    List<SaleTransaction> sales,
  ) {
    final map = <String, _CustomerSummary>{};

    for (final c in savedCustomers) {
      final key = c.phone.trim().isNotEmpty
          ? c.phone.trim()
          : 'name:${c.name.trim().toLowerCase()}';
      map[key] = _CustomerSummary(
        key: key,
        savedDocId: c.id,
        name: c.name,
        phone: c.phone,
        bills: [],
      );
    }

    for (final sale in sales) {
      final phone = sale.customerPhone.trim();
      final name = sale.customerName.trim();
      if (phone.isEmpty &&
          (name.isEmpty || name.toLowerCase() == 'walk-in customer')) {
        continue;
      }

      final key = phone.isNotEmpty ? phone : 'name:${name.toLowerCase()}';
      final existing = map[key];
      if (existing != null) {
        existing.bills.add(sale);
      } else {
        map[key] = _CustomerSummary(
          key: key,
          name: name.isEmpty ? phone : name,
          phone: phone,
          bills: [sale],
        );
      }
    }

    final list = map.values.toList();
    list.sort((a, b) {
      final pendingCmp = b.pendingAmount.compareTo(a.pendingAmount);
      if (pendingCmp != 0) return pendingCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() => _searchQuery = value.trim().toLowerCase());
              },
              decoration: InputDecoration(
                hintText: 'Search customers by name or mobile number...',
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
            child: StreamBuilder<List<Customer>>(
              stream: _customerService.watchCustomers(),
              builder: (context, customerSnap) {
                return StreamBuilder<List<SaleTransaction>>(
                  stream: _billingService.watchSales(),
                  builder: (context, salesSnap) {
                    if (customerSnap.connectionState ==
                            ConnectionState.waiting ||
                        salesSnap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final allCustomers = _buildCustomerSummaries(
                      customerSnap.data ?? [],
                      salesSnap.data ?? [],
                    );

                    final totalPendingAmount = allCustomers.fold<double>(
                      0.0,
                      (sum, c) => sum + c.pendingAmount,
                    );
                    final pendingCustomerCount = allCustomers
                        .where((c) => c.pendingAmount > 0)
                        .length;

                    final filtered = allCustomers.where((c) {
                      if (_filter == _CustomerFilter.pendingOnly &&
                          c.pendingAmount <= 0) {
                        return false;
                      }
                      if (_searchQuery.isEmpty) return true;
                      return c.name.toLowerCase().contains(_searchQuery) ||
                          c.phone.toLowerCase().contains(_searchQuery);
                    }).toList();

                    return Column(
                      children: [
                        if (totalPendingAmount > 0)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.warningColor.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.warningColor.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.account_balance_wallet_outlined,
                                  color: AppTheme.warningColor,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Pending: ${Formatters.currency(totalPendingAmount)} across $pendingCustomerCount customer${pendingCustomerCount == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.secondaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              FilterChip(
                                label: Text(
                                  'All Customers (${allCustomers.length})',
                                ),
                                selected: _filter == _CustomerFilter.all,
                                onSelected: (_) => setState(
                                  () => _filter = _CustomerFilter.all,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'Pending Bills ($pendingCustomerCount)',
                                ),
                                selected:
                                    _filter == _CustomerFilter.pendingOnly,
                                onSelected: (_) => setState(
                                  () => _filter = _CustomerFilter.pendingOnly,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: allCustomers.isEmpty
                              ? const EmptyState(
                                  icon: Icons.people_outline_rounded,
                                  title: 'No customers yet',
                                  subtitle:
                                      'Enter a customer name & mobile in Billing, or tap "+ Add Customer".',
                                )
                              : filtered.isEmpty
                              ? const EmptyState(
                                  icon: Icons.search_off_rounded,
                                  title: 'No matching customers',
                                  subtitle:
                                      'Try a different name, mobile number, or filter.',
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    16,
                                    88,
                                  ),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final c = filtered[index];
                                    final hasPending = c.pendingAmount > 0;

                                    return Card(
                                      child: ListTile(
                                        onTap: () {
                                          Navigator.push<void>(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  CustomerDetailScreen(
                                                    customerKey: c.key,
                                                    customerName: c.name,
                                                    customerPhone: c.phone,
                                                  ),
                                            ),
                                          );
                                        },
                                        contentPadding:
                                            const EdgeInsets.fromLTRB(
                                              14,
                                              6,
                                              4,
                                              6,
                                            ),
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              (hasPending
                                                      ? AppTheme.warningColor
                                                      : AppTheme.primaryColor)
                                                  .withValues(alpha: 0.14),
                                          child: Text(
                                            c.name.isNotEmpty
                                                ? c.name[0].toUpperCase()
                                                : '?',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: hasPending
                                                  ? AppTheme.warningColor
                                                  : AppTheme.primaryColor,
                                            ),
                                          ),
                                        ),
                                        title: Text(
                                          c.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(
                                          '${c.phone.isNotEmpty ? c.phone : 'No mobile'} • ${c.purchaseBills.length} bill${c.purchaseBills.length == 1 ? '' : 's'} • Total ${Formatters.currency(c.totalSpent)}',
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  hasPending
                                                      ? Formatters.currency(
                                                          c.pendingAmount,
                                                        )
                                                      : 'All Paid',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: hasPending
                                                        ? AppTheme.errorColor
                                                        : AppTheme.successColor,
                                                  ),
                                                ),
                                                if (hasPending)
                                                  Text(
                                                    'pending due',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          Colors.grey.shade600,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            PopupMenuButton<String>(
                                              onSelected: (action) {
                                                if (action == 'edit') {
                                                  _showCustomerFormDialog(
                                                    existing: c,
                                                  );
                                                } else if (action == 'delete') {
                                                  _confirmDeleteCustomer(c);
                                                }
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                  value: 'edit',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.edit_outlined,
                                                        size: 18,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text('Edit'),
                                                    ],
                                                  ),
                                                ),
                                                PopupMenuItem(
                                                  value: 'delete',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .delete_outline_rounded,
                                                        size: 18,
                                                        color:
                                                            AppTheme.errorColor,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text('Delete'),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCustomerFormDialog(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Customer'),
      ),
    );
  }
}

enum _DetailBillFilter { all, unpaid, duesPaid }

/// Shows all purchase bills & dues payment bills for a customer.
class CustomerDetailScreen extends StatefulWidget {
  final String customerKey;
  final String customerName;
  final String customerPhone;

  const CustomerDetailScreen({
    super.key,
    required this.customerKey,
    required this.customerName,
    required this.customerPhone,
  });

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  final _billingService = BillingService();
  _DetailBillFilter _billFilter = _DetailBillFilter.all;
  bool _isBusy = false;

  bool _matchesCustomer(SaleTransaction sale) {
    final phone = sale.customerPhone.trim();
    if (widget.customerPhone.isNotEmpty && phone.isNotEmpty) {
      return phone == widget.customerPhone.trim();
    }
    return 'name:${sale.customerName.trim().toLowerCase()}' ==
        widget.customerKey;
  }

  Future<void> _recordPayment(
    double pendingTotal, {
    double? initialAmount,
    String itemLabel = 'Pending Dues Payment',
  }) async {
    if (pendingTotal <= 0.005 || _isBusy) return;

    final startAmount = (initialAmount ?? pendingTotal).clamp(
      0.0,
      pendingTotal,
    );
    final amountController = TextEditingController(
      text: startAmount.toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();
    String method = 'Cash';

    final result = await showDialog<(double, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final parsed = double.tryParse(amountController.text.trim()) ?? 0.0;
          final remainingAfter = (pendingTotal - parsed).clamp(
            0.0,
            double.infinity,
          );
          final halfAmount = double.parse((pendingTotal / 2).toStringAsFixed(2));

          return AlertDialog(
            title: const Text('Pay Dues & Generate Bill'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Pending: ${Formatters.currency(pendingTotal)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.errorColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Amount Paying Now (₹)',
                        prefixIcon: Icon(Icons.currency_rupee_rounded),
                      ),
                      validator: (value) {
                        final val = double.tryParse(value?.trim() ?? '');
                        if (val == null || val <= 0) {
                          return 'Enter an amount greater than 0';
                        }
                        if (val > pendingTotal + 0.01) {
                          return 'Cannot exceed ${Formatters.currency(pendingTotal)}';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: Text(
                            'Half (${Formatters.currency(halfAmount)})',
                          ),
                          onPressed: () {
                            amountController.text = halfAmount.toStringAsFixed(
                              2,
                            );
                            setDialogState(() {});
                          },
                        ),
                        ActionChip(
                          label: Text(
                            'Full (${Formatters.currency(pendingTotal)})',
                          ),
                          onPressed: () {
                            amountController.text = pendingTotal
                                .toStringAsFixed(2);
                            setDialogState(() {});
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Payment Method',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.payments_outlined, size: 17),
                          label: const Text('Cash'),
                          selected: method == 'Cash',
                          onSelected: (_) =>
                              setDialogState(() => method = 'Cash'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          avatar: const Icon(Icons.qr_code_2_rounded, size: 17),
                          label: const Text('Online'),
                          selected: method == 'Online',
                          onSelected: (_) =>
                              setDialogState(() => method = 'Online'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Remaining Due After Bill: ${Formatters.currency(remainingAfter)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: remainingAfter <= 0.005
                            ? AppTheme.successColor
                            : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  Navigator.pop(ctx, (
                    double.parse(amountController.text.trim()),
                    method,
                  ));
                },
                child: const Text('Generate Dues Bill'),
              ),
            ],
          );
        },
      ),
    );

    if (result == null) return;

    setState(() => _isBusy = true);
    try {
      final dueBill = await _billingService.createDuePaymentBill(
        customerName: widget.customerName,
        customerPhone: widget.customerPhone,
        amount: result.$1,
        paymentMethod: result.$2,
        itemLabel: itemLabel,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => SleekBillReceiptDialog(sale: dueBill),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to create dues bill: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _formatDateOnly(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  Future<void> _showStatementDateDialog(
    List<SaleTransaction> allBills,
    double overallPending,
  ) async {
    final now = DateTime.now();
    bool allTime = true;
    DateTime fromDate = DateTime(now.year, now.month, 1);
    DateTime toDate = now;
    String billType = 'All Bills'; // 'All Bills', 'Unpaid', 'Paid', 'Dues Paid'

    List<SaleTransaction> getMatchingBills() {
      return allBills.where((b) {
        final matchesType = switch (billType) {
          'Unpaid' => !b.isDuePayment && !b.isPaid,
          'Paid' => !b.isDuePayment && b.isPaid,
          'Dues Paid' => b.isDuePayment,
          _ => true,
        };
        if (!matchesType) return false;
        if (allTime) return true;
        final start = DateTime(fromDate.year, fromDate.month, fromDate.day);
        final end = DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59);
        return !b.createdAt.isBefore(start) && !b.createdAt.isAfter(end);
      }).toList();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final matching = getMatchingBills();

          return AlertDialog(
            title: const Text('Customer Statement'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Include Bills',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final type in const [
                        'All Bills',
                        'Unpaid',
                        'Paid',
                        'Dues Paid',
                      ])
                        ChoiceChip(
                          label: Text(type),
                          selected: billType == type,
                          onSelected: (_) =>
                              setDialogState(() => billType = type),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Date Range',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('All Dates'),
                        selected: allTime,
                        onSelected: (_) => setDialogState(() => allTime = true),
                      ),
                      ChoiceChip(
                        label: const Text('This Month'),
                        selected:
                            !allTime &&
                            fromDate.year == now.year &&
                            fromDate.month == now.month &&
                            fromDate.day == 1,
                        onSelected: (_) {
                          setDialogState(() {
                            allTime = false;
                            fromDate = DateTime(now.year, now.month, 1);
                            toDate = now;
                          });
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Last 7 Days'),
                        selected:
                            !allTime &&
                            toDate.difference(fromDate).inDays == 6,
                        onSelected: (_) {
                          setDialogState(() {
                            allTime = false;
                            fromDate = now.subtract(const Duration(days: 6));
                            toDate = now;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: fromDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          allTime = false;
                          fromDate = picked;
                          if (toDate.isBefore(fromDate)) {
                            toDate = fromDate;
                          }
                        });
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text('From: ${_formatDateOnly(fromDate)}'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: toDate.isBefore(fromDate)
                            ? fromDate
                            : toDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          allTime = false;
                          toDate = picked;
                          if (toDate.isBefore(fromDate)) {
                            fromDate = toDate;
                          }
                        });
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text('To: ${_formatDateOnly(toDate)}'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    allTime
                        ? '${matching.length} bill(s) ($billType • All Dates)'
                        : '${matching.length} bill(s) ($billType • ${_formatDateOnly(fromDate)} to ${_formatDateOnly(toDate)})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: matching.isEmpty
                          ? AppTheme.errorColor
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              OutlinedButton.icon(
                onPressed: matching.isEmpty
                    ? null
                    : () async {
                        Navigator.pop(ctx);
                        await BillPdfService.shareCustomerStatementPdf(
                          customerName: widget.customerName,
                          customerPhone: widget.customerPhone,
                          bills: matching,
                          filterLabel: billType,
                          overallPending: overallPending,
                          fromDate: allTime ? null : fromDate,
                          toDate: allTime ? null : toDate,
                          printInstead: true,
                        );
                      },
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Print'),
              ),
              ElevatedButton.icon(
                onPressed: matching.isEmpty
                    ? null
                    : () async {
                        Navigator.pop(ctx);
                        await BillPdfService.shareCustomerStatementPdf(
                          customerName: widget.customerName,
                          customerPhone: widget.customerPhone,
                          bills: matching,
                          filterLabel: billType,
                          overallPending: overallPending,
                          fromDate: allTime ? null : fromDate,
                          toDate: allTime ? null : toDate,
                        );
                      },
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share PDF'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SaleTransaction>>(
      stream: _billingService.watchSales(),
      builder: (context, snapshot) {
        final bills = (snapshot.data ?? []).where(_matchesCustomer).toList();
        final purchaseBills = bills.where((b) => !b.isDuePayment).toList();
        final duePaymentBills = bills.where((b) => b.isDuePayment).toList();
        final unpaidPurchaseBills = purchaseBills
            .where((b) => !b.isPaid)
            .toList();

        final totalSpent = purchaseBills.fold<double>(
          0.0,
          (sum, b) => sum + b.totalAmount,
        );
        final paidTotal =
            purchaseBills.fold<double>(0.0, (sum, b) => sum + b.paidAmount) +
            duePaymentBills.fold<double>(0.0, (sum, b) => sum + b.totalAmount);
        final pendingTotal = (totalSpent - paidTotal).clamp(
          0.0,
          double.infinity,
        );

        final filteredBills = switch (_billFilter) {
          _DetailBillFilter.all => bills,
          _DetailBillFilter.unpaid => unpaidPurchaseBills,
          _DetailBillFilter.duesPaid => duePaymentBills,
        };

        return Scaffold(
          appBar: AppBar(
            title: Text(widget.customerName),
            actions: [
              if (bills.isNotEmpty)
                IconButton(
                  tooltip: 'Share Statement PDF',
                  onPressed: _isBusy
                      ? null
                      : () => _showStatementDateDialog(bills, pendingTotal),
                  icon: const Icon(Icons.share_rounded),
                ),
            ],
          ),
          body: snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.customerName,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (widget.customerPhone.isNotEmpty)
                                        Text(
                                          widget.customerPhone,
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    '${purchaseBills.length} bill${purchaseBills.length == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  _StatCol(
                                    label: 'Total Billed',
                                    value: Formatters.currency(totalSpent),
                                    color: AppTheme.secondaryColor,
                                  ),
                                  _StatCol(
                                    label: 'Paid',
                                    value: Formatters.currency(paidTotal),
                                    color: AppTheme.successColor,
                                  ),
                                  _StatCol(
                                    label: 'Pending',
                                    value: Formatters.currency(pendingTotal),
                                    color: pendingTotal > 0
                                        ? AppTheme.errorColor
                                        : AppTheme.successColor,
                                  ),
                                ],
                              ),
                              if (pendingTotal > 0.005) ...[
                                const SizedBox(height: 14),
                                ElevatedButton.icon(
                                  onPressed: _isBusy
                                      ? null
                                      : () => _recordPayment(pendingTotal),
                                  icon: const Icon(
                                    Icons.receipt_long_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Pay Dues & Generate Bill (${Formatters.currency(pendingTotal)})',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (bills.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            FilterChip(
                              label: Text('All (${bills.length})'),
                              selected: _billFilter == _DetailBillFilter.all,
                              onSelected: (_) => setState(
                                () => _billFilter = _DetailBillFilter.all,
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: Text(
                                'Unpaid Bills (${unpaidPurchaseBills.length})',
                              ),
                              selected: _billFilter == _DetailBillFilter.unpaid,
                              onSelected: (_) => setState(
                                () => _billFilter = _DetailBillFilter.unpaid,
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: Text(
                                'Dues Paid (${duePaymentBills.length})',
                              ),
                              selected:
                                  _billFilter == _DetailBillFilter.duesPaid,
                              onSelected: (_) => setState(
                                () => _billFilter = _DetailBillFilter.duesPaid,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: bills.isEmpty
                          ? const EmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: 'No bills for this customer yet',
                              subtitle:
                                  'Bills created with this customer will appear here.',
                            )
                          : filteredBills.isEmpty
                          ? const EmptyState(
                              icon: Icons.check_circle_outline_rounded,
                              title: 'No bills in this filter',
                              subtitle: 'Try selecting All or another tab.',
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              itemCount: filteredBills.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final sale = filteredBills[index];
                                return Card(
                                  child: ListTile(
                                    onTap: () {
                                      showDialog<void>(
                                        context: context,
                                        builder: (_) =>
                                            SleekBillReceiptDialog(sale: sale),
                                      );
                                    },
                                    title: Row(
                                      children: [
                                        Text(
                                          sale.billNumber,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                (sale.isDuePayment
                                                        ? AppTheme.primaryColor
                                                        : (sale.isPaid
                                                              ? AppTheme
                                                                    .successColor
                                                              : AppTheme
                                                                    .warningColor))
                                                    .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            sale.isDuePayment
                                                ? 'DUES PAID • ${sale.paymentMethod.toUpperCase()}'
                                                : (sale.isPaid
                                                      ? 'PAID • ${sale.paymentMethod.toUpperCase()}'
                                                      : sale.statusLabel),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: sale.isDuePayment
                                                  ? AppTheme.primaryColor
                                                  : (sale.isPaid
                                                        ? AppTheme.successColor
                                                        : AppTheme
                                                              .warningColor),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      sale.isDuePayment
                                          ? 'Dues Payment • ${Formatters.dateTime(sale.createdAt)}'
                                          : Formatters.dateTime(sale.createdAt),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          Formatters.currency(sale.totalAmount),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                            color: sale.isDuePayment
                                                ? AppTheme.primaryColor
                                                : null,
                                          ),
                                        ),
                                        if (!sale.isDuePayment &&
                                            !sale.isPaid &&
                                            pendingTotal > 0.005) ...[
                                          const SizedBox(width: 8),
                                          TextButton(
                                            onPressed: () => _recordPayment(
                                              pendingTotal,
                                              initialAmount: sale.totalAmount,
                                              itemLabel:
                                                  'Dues Payment (${sale.billNumber})',
                                            ),
                                            child: const Text('Pay'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StatCol extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCol({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}
