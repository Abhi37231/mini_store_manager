import 'package:flutter/material.dart';
import '../../models/product.dart';
import '../../models/sale_transaction.dart';
import '../../models/store_profile.dart';
import '../../services/billing_service.dart';
import '../../services/product_service.dart';
import '../../services/store_profile_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/summary_card.dart';
import 'payment_transactions_screen.dart';

/// Live store overview showing KPIs, payments received, sales summary (with privacy Eye toggle),
/// low-stock alerts, and recent bills.
class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _productService = ProductService();
  final _billingService = BillingService();
  final _profileService = StoreProfileService();
  bool _hideSalesAmounts = false;

  String _maskCurrency(double amount) {
    return _hideSalesAmounts ? '₹•••••' : Formatters.currency(amount);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StoreProfile>(
      stream: _profileService.watchProfile(),
      builder: (context, profileSnap) {
        final profile = profileSnap.data;
        return StreamBuilder<List<Product>>(
          stream: _productService.watchProducts(),
          builder: (context, productSnap) {
            return StreamBuilder<List<SaleTransaction>>(
              stream: _billingService.watchSales(),
              builder: (context, salesSnap) {
                if (productSnap.connectionState == ConnectionState.waiting ||
                    salesSnap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final products = productSnap.data ?? [];
                final sales = salesSnap.data ?? [];
                final purchaseSales = sales
                    .where((s) => !s.isDuePayment)
                    .toList();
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

                // Calculate store-wide pending dues per customer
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

                final allPayments = sales.expand((s) => s.payments);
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

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 800;

                    final headerBanner = Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F766E), Color(0xFF115E59)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.storefront_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile?.shopName ?? 'Mini Store Manager',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (profile != null &&
                                          profile.ownerName.isNotEmpty)
                                      ? 'Welcome back, ${profile.ownerName}'
                                      : 'Daily Inventory & Billing Overview',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: _hideSalesAmounts
                                ? 'Show Sales Summary'
                                : 'Hide Sales Summary',
                            onPressed: () {
                              setState(
                                () => _hideSalesAmounts = !_hideSalesAmounts,
                              );
                            },
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.16,
                              ),
                            ),
                            icon: Icon(
                              _hideSalesAmounts
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    );

                    final kpiCards = [
                      SummaryCard(
                        title: "Today's Sales",
                        value: _maskCurrency(todayRevenue),
                        icon: Icons.currency_rupee_rounded,
                        color: AppTheme.successColor,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                      SummaryCard(
                        title: 'Total Transactions',
                        value: _hideSalesAmounts
                            ? '••'
                            : '${purchaseSales.length}',
                        icon: Icons.receipt_long_rounded,
                        color: AppTheme.primaryColor,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                      SummaryCard(
                        title: 'Total Products',
                        value: '${products.length}',
                        icon: Icons.inventory_2_rounded,
                        color: const Color(0xFF2563EB),
                        onTap: () => widget.onNavigateTab(1),
                      ),
                      SummaryCard(
                        title: 'Low / Out of Stock',
                        value: '${lowStockItems.length}',
                        icon: Icons.warning_amber_rounded,
                        color: lowStockItems.isEmpty
                            ? AppTheme.successColor
                            : AppTheme.warningColor,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ];

                    final quickActions = Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => widget.onNavigateTab(3),
                            icon: const Icon(Icons.point_of_sale_rounded),
                            label: const Text('New Bill'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => widget.onNavigateTab(5),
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
                                todayText: _maskCurrency(onlineToday),
                                allTimeText: _maskCurrency(onlineAll),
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
                                todayText: _maskCurrency(cashToday),
                                allTimeText: _maskCurrency(cashAll),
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
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Sales Summary',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: _hideSalesAmounts
                                      ? 'Show Amounts'
                                      : 'Hide Amounts',
                                  onPressed: () {
                                    setState(
                                      () => _hideSalesAmounts =
                                          !_hideSalesAmounts,
                                    );
                                  },
                                  icon: Icon(
                                    _hideSalesAmounts
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 20,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _SummaryRow(
                              label: "Today's Bills",
                              value: _hideSalesAmounts
                                  ? '••'
                                  : '${todaySales.length}',
                            ),
                            const Divider(height: 18),
                            _SummaryRow(
                              label: 'All-Time Revenue',
                              value: _maskCurrency(totalRevenue),
                            ),
                            const Divider(height: 18),
                            _SummaryRow(
                              label: 'Pending (Unpaid) Bills',
                              value: _maskCurrency(pendingAmount),
                            ),
                            const Divider(height: 18),
                            _SummaryRow(
                              label: 'Average Bill Value',
                              value: _maskCurrency(avgBill),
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
                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            headerBanner,
                            const SizedBox(height: 16),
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

                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          headerBanner,
                          const SizedBox(height: 20),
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
                              Expanded(flex: 7, child: recentSalesSection),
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
          onAction: () => widget.onNavigateTab(2),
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
          onAction: () => widget.onNavigateTab(4),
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
                    _maskCurrency(sale.totalAmount),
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
  final String todayText;
  final String allTimeText;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _PaymentMethodCard({
    required this.title,
    required this.todayText,
    required this.allTimeText,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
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
                'Today: $todayText',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'All Time: $allTimeText',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
