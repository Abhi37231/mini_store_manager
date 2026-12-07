import 'package:flutter/material.dart';
import '../../models/product.dart';
import '../../models/sale_transaction.dart';
import '../../services/billing_service.dart';
import '../../services/product_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/summary_card.dart';
import 'payment_transactions_screen.dart';

/// Live store overview showing KPIs, sales summary, low-stock alerts, and recent bills.
/// Adapts between a 2-column mobile layout and a 4-column + split-pane web/desktop layout.
class DashboardScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final productService = ProductService();
    final billingService = BillingService();

    return StreamBuilder<List<Product>>(
      stream: productService.watchProducts(),
      builder: (context, productSnap) {
        return StreamBuilder<List<SaleTransaction>>(
          stream: billingService.watchSales(),
          builder: (context, salesSnap) {
            if (productSnap.connectionState == ConnectionState.waiting ||
                salesSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final products = productSnap.data ?? [];
            final sales = salesSnap.data ?? [];
            final purchaseSales = sales.where((s) => !s.isDuePayment).toList();
            final now = DateTime.now();

            final todaySales = purchaseSales
                .where((s) => Formatters.isSameDay(s.createdAt, now))
                .toList();
            final todayRevenue = todaySales.fold<double>(
              0.0,
              (sum, s) => sum + s.totalAmount,
            );
            final totalRevenue = purchaseSales.fold<double>(
              0.0,
              (sum, s) => sum + s.totalAmount,
            );
            final avgBill = purchaseSales.isEmpty
                ? 0.0
                : totalRevenue / purchaseSales.length;

            final lowStockItems = products
                .where((p) => p.isLowStock || p.isOutOfStock)
                .toList();
            final recentSales = purchaseSales.take(5).toList();

            return LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 800;

                final kpiCards = [
                  SummaryCard(
                    title: "Today's Sales",
                    value: Formatters.currency(todayRevenue),
                    icon: Icons.currency_rupee_rounded,
                    color: AppTheme.successColor,
                    onTap: () => onNavigateTab(4),
                  ),
                  SummaryCard(
                    title: 'Total Transactions',
                    value: '${purchaseSales.length}',
                    icon: Icons.receipt_long_rounded,
                    color: AppTheme.primaryColor,
                    onTap: () => onNavigateTab(4),
                  ),
                  SummaryCard(
                    title: 'Total Products',
                    value: '${products.length}',
                    icon: Icons.inventory_2_rounded,
                    color: const Color(0xFF2563EB),
                    onTap: () => onNavigateTab(1),
                  ),
                  SummaryCard(
                    title: 'Low / Out of Stock',
                    value: '${lowStockItems.length}',
                    icon: Icons.warning_amber_rounded,
                    color: lowStockItems.isEmpty
                        ? AppTheme.successColor
                        : AppTheme.warningColor,
                    onTap: () => onNavigateTab(2),
                  ),
                ];

                final quickActions = Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => onNavigateTab(3),
                        icon: const Icon(Icons.point_of_sale_rounded),
                        label: const Text('New Bill'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => onNavigateTab(5),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.people_outline_rounded),
                        label: const Text('Customers'),
                      ),
                    ),
                  ],
                );

                // Calculate store-wide pending dues per customer (total billed - total paid)
                final billedByCustomer = <String, double>{};
                final paidByCustomer = <String, double>{};
                for (final s in sales) {
                  final phone = s.customerPhone.trim();
                  final key = phone.isNotEmpty
                      ? phone
                      : 'name:${s.customerName.trim().toLowerCase()}:${s.id}';
                  final groupKey = phone.isNotEmpty
                      ? phone
                      : (s.customerName.trim().toLowerCase() ==
                                'walk-in customer'
                            ? key
                            : 'name:${s.customerName.trim().toLowerCase()}');
                  if (s.isDuePayment) {
                    paidByCustomer[groupKey] =
                        (paidByCustomer[groupKey] ?? 0.0) + s.totalAmount;
                  } else {
                    billedByCustomer[groupKey] =
                        (billedByCustomer[groupKey] ?? 0.0) + s.totalAmount;
                    paidByCustomer[groupKey] =
                        (paidByCustomer[groupKey] ?? 0.0) + s.paidAmount;
                  }
                }
                double pendingAmount = 0.0;
                for (final entry in billedByCustomer.entries) {
                  final diff = entry.value - (paidByCustomer[entry.key] ?? 0.0);
                  if (diff > 0.005) {
                    pendingAmount += diff;
                  }
                }

                final allPayments = sales.expand(
                  (s) => s.payments,
                );

                final onlineToday = allPayments
                    .where(
                      (p) =>
                          p.method == 'Online' &&
                          Formatters.isSameDay(p.paidAt, now),
                    )
                    .fold<double>(0.0, (sum, p) => sum + p.amount);
                final onlineAll = allPayments
                    .where((p) => p.method == 'Online')
                    .fold<double>(0.0, (sum, p) => sum + p.amount);

                final cashToday = allPayments
                    .where(
                      (p) =>
                          p.method == 'Cash' &&
                          Formatters.isSameDay(p.paidAt, now),
                    )
                    .fold<double>(0.0, (sum, p) => sum + p.amount);
                final cashAll = allPayments
                    .where((p) => p.method == 'Cash')
                    .fold<double>(0.0, (sum, p) => sum + p.amount);

                final paymentsSection = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Payments Received',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _PaymentMethodCard(
                            title: 'Online',
                            todayAmount: onlineToday,
                            allTimeAmount: onlineAll,
                            icon: Icons.qr_code_2_rounded,
                            color: const Color(0xFF2563EB),
                            onTap: () {
                              Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const PaymentTransactionsScreen(
                                        initialMethod: 'Online',
                                      ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PaymentMethodCard(
                            title: 'Cash',
                            todayAmount: cashToday,
                            allTimeAmount: cashAll,
                            icon: Icons.payments_outlined,
                            color: AppTheme.successColor,
                            onTap: () {
                              Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const PaymentTransactionsScreen(
                                        initialMethod: 'Cash',
                                      ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                final salesSummaryCard = Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Sales Summary',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _SummaryRow(
                          label: "Today's Bills",
                          value: '${todaySales.length}',
                        ),
                        const Divider(height: 18),
                        _SummaryRow(
                          label: 'All-Time Revenue',
                          value: Formatters.currency(totalRevenue),
                        ),
                        const Divider(height: 18),
                        _SummaryRow(
                          label: 'Pending (Unpaid) Bills',
                          value: Formatters.currency(pendingAmount),
                        ),
                        const Divider(height: 18),
                        _SummaryRow(
                          label: 'Average Bill Value',
                          value: Formatters.currency(avgBill),
                        ),
                      ],
                    ),
                  ),
                );

                final lowStockSection = _buildLowStockSection(
                  lowStockItems,
                  limit: isWide ? 5 : 3,
                );
                final recentSalesSection = _buildRecentSalesSection(
                  recentSales,
                  limit: isWide ? 5 : 3,
                );

                if (!isWide) {
                  // Mobile app layout (unchanged)
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.28,
                          children: kpiCards,
                        ),
                        const SizedBox(height: 16),
                        quickActions,
                        const SizedBox(height: 20),
                        paymentsSection,
                        const SizedBox(height: 20),
                        salesSummaryCard,
                        const SizedBox(height: 20),
                        lowStockSection,
                        const SizedBox(height: 16),
                        recentSalesSection,
                      ],
                    ),
                  );
                }

                // Web / Desktop layout
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GridView.count(
                        crossAxisCount: 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 1.75,
                        children: kpiCards,
                      ),
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                quickActions,
                                const SizedBox(height: 16),
                                paymentsSection,
                                const SizedBox(height: 16),
                                salesSummaryCard,
                                const SizedBox(height: 20),
                                lowStockSection,
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 7,
                            child: recentSalesSection,
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildLowStockSection(List<Product> lowStockItems, {int limit = 3}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Low-Stock Alerts',
          actionLabel: 'View Stock',
          onAction: () => onNavigateTab(2),
        ),
        const SizedBox(height: 8),
        if (lowStockItems.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.check_circle_outline_rounded,
                color: AppTheme.successColor,
              ),
              title: const Text('All stock levels are healthy'),
              subtitle: Text(
                'No products have ${Product.lowStockThreshold} or fewer items left.',
              ),
            ),
          )
        else
          ...lowStockItems.take(limit).map(
            (product) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(
                    Icons.warning_amber_rounded,
                    color: product.isOutOfStock
                        ? AppTheme.errorColor
                        : AppTheme.warningColor,
                  ),
                  title: Text(
                    product.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(product.category),
                  trailing: Text(
                    product.isOutOfStock
                        ? 'Out of stock'
                        : '${Formatters.quantity(product.quantity)} ${product.unit} left',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: product.isOutOfStock
                          ? AppTheme.errorColor
                          : AppTheme.warningColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRecentSalesSection(
    List<SaleTransaction> recentSales, {
    int limit = 3,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Recent Sales',
          actionLabel: 'View All',
          onAction: () => onNavigateTab(4),
        ),
        const SizedBox(height: 8),
        if (recentSales.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.receipt_long_outlined),
              title: Text('No recent sales'),
              subtitle: Text('Generate your first bill in the Billing tab.'),
            ),
          )
        else
          ...recentSales.take(limit).map(
            (sale) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryColor.withValues(
                      alpha: 0.12,
                    ),
                    child: const Icon(
                      Icons.receipt_rounded,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  title: Text(
                    '${sale.billNumber} • ${sale.customerName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(Formatters.dateTime(sale.createdAt)),
                  trailing: Text(
                    Formatters.currency(sale.totalAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        TextButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade700)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class _PaymentMethodCard extends StatelessWidget {
  final String title;
  final double todayAmount;
  final double allTimeAmount;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _PaymentMethodCard({
    required this.title,
    required this.todayAmount,
    required this.allTimeAmount,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: color, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: Colors.grey.shade500,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Today: ${Formatters.currency(todayAmount)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'All Time: ${Formatters.currency(allTimeAmount)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
