import 'package:flutter/material.dart';
import '../../models/sale_transaction.dart';
import '../../services/billing_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleek_bill_receipt.dart';
import 'edit_sale_sheet.dart';

enum _SalesDateFilter { all, today, last7Days }

/// Displays completed bills with search, date filters, bill details, edit, and delete.
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final _billingService = BillingService();
  final _searchController = TextEditingController();
  String _searchQuery = '';
  _SalesDateFilter _dateFilter = _SalesDateFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openEditSale(SaleTransaction sale) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EditSaleSheet(sale: sale),
    );

    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${sale.billNumber} updated successfully!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    }
  }

  Future<void> _confirmDeleteSale(SaleTransaction sale) async {
    bool restoreStock = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Delete ${sale.billNumber}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to delete this bill for ${sale.customerName} (${Formatters.currency(sale.totalAmount)})?',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: restoreStock,
                onChanged: (value) {
                  setDialogState(() => restoreStock = value ?? true);
                },
                title: const Text('Restore items back to inventory'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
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
        await _billingService.deleteSale(sale, restoreStock: restoreStock);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              restoreStock
                  ? '${sale.billNumber} deleted & stock restored.'
                  : '${sale.billNumber} deleted.',
            ),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete bill: $e'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  void _showBillDetails(SaleTransaction sale) {
    showDialog<void>(
      context: context,
      builder: (_) => SleekBillReceiptDialog(
        sale: sale,
        onEdit: () => _openEditSale(sale),
        onDelete: () => _confirmDeleteSale(sale),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchController,
            onChanged: (value) {
              setState(() => _searchQuery = value.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: 'Search by bill #, customer, or product...',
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              FilterChip(
                label: const Text('All Sales'),
                selected: _dateFilter == _SalesDateFilter.all,
                onSelected: (_) =>
                    setState(() => _dateFilter = _SalesDateFilter.all),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Today'),
                selected: _dateFilter == _SalesDateFilter.today,
                onSelected: (_) =>
                    setState(() => _dateFilter = _SalesDateFilter.today),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Last 7 Days'),
                selected: _dateFilter == _SalesDateFilter.last7Days,
                onSelected: (_) =>
                    setState(() => _dateFilter = _SalesDateFilter.last7Days),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<SaleTransaction>>(
            stream: _billingService.watchSales(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load sales history',
                  subtitle: snapshot.error.toString(),
                );
              }

              final allSales = snapshot.data ?? [];
              if (allSales.isEmpty) {
                return const EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No sales recorded yet',
                  subtitle: 'Completed bills from Billing will appear here.',
                );
              }

              final now = DateTime.now();
              final sevenDaysAgo = now.subtract(const Duration(days: 7));

              final filtered = allSales.where((sale) {
                if (_dateFilter == _SalesDateFilter.today &&
                    !Formatters.isSameDay(sale.createdAt, now)) {
                  return false;
                }
                if (_dateFilter == _SalesDateFilter.last7Days &&
                    sale.createdAt.isBefore(sevenDaysAgo)) {
                  return false;
                }
                if (_searchQuery.isEmpty) return true;

                final matchesBill =
                    sale.billNumber.toLowerCase().contains(_searchQuery);
                final matchesCustomer =
                    sale.customerName.toLowerCase().contains(_searchQuery) ||
                    sale.customerPhone.toLowerCase().contains(_searchQuery);
                final matchesItem = sale.items.any(
                  (item) => item.name.toLowerCase().contains(_searchQuery),
                );
                return matchesBill || matchesCustomer || matchesItem;
              }).toList();

              if (filtered.isEmpty) {
                return const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching bills',
                  subtitle: 'Try clearing the search or changing the filter.',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final sale = filtered[index];
                  final productSummary = sale.items
                      .map((e) => '${e.name} (${Formatters.quantity(e.quantity)} ${e.unit})')
                      .join(', ');

                  return Card(
                    child: InkWell(
                      onTap: () => _showBillDetails(sale),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.12),
                              child: Icon(
                                Icons.receipt_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        sale.billNumber,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (!sale.isPaid)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.warningColor
                                                .withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            sale.statusLabel,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.warningColor,
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                (sale.paymentMethod == 'Online'
                                                        ? const Color(
                                                            0xFF2563EB,
                                                          )
                                                        : AppTheme.successColor)
                                                    .withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            sale.isDuePayment
                                                ? 'DUES PAID • ${sale.paymentMethod.toUpperCase()}'
                                                : sale.paymentMethod
                                                      .toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: sale.isDuePayment
                                                  ? AppTheme.primaryColor
                                                  : (sale.paymentMethod ==
                                                            'Online'
                                                        ? const Color(
                                                            0xFF2563EB,
                                                          )
                                                        : AppTheme
                                                              .successColor),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    sale.customerPhone.isNotEmpty
                                        ? '${sale.customerName} (${sale.customerPhone})'
                                        : sale.customerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$productSummary • ${Formatters.dateTime(sale.createdAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              Formatters.currency(sale.totalAmount),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'edit') {
                                  _openEditSale(sale);
                                } else if (action == 'delete') {
                                  _confirmDeleteSale(sale);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      Icon(Icons.edit_outlined, size: 18),
                                      SizedBox(width: 8),
                                      Text('Edit Bill'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppTheme.errorColor,
                                      ),
                                      SizedBox(width: 8),
                                      Text('Delete Bill'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
