import 'package:flutter/material.dart';
import '../../models/sale_transaction.dart';
import '../../services/billing_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleek_bill_receipt.dart';

class _PaymentRow {
  final SaleTransaction sale;
  final PaymentEntry entry;

  const _PaymentRow({required this.sale, required this.entry});
}

/// Displays Online or Cash payments received (including partial dues payments)
/// with Today / All Time totals and customer names.
class PaymentTransactionsScreen extends StatefulWidget {
  final String initialMethod; // 'Online' or 'Cash'

  const PaymentTransactionsScreen({
    super.key,
    required this.initialMethod,
  });

  @override
  State<PaymentTransactionsScreen> createState() =>
      _PaymentTransactionsScreenState();
}

class _PaymentTransactionsScreenState extends State<PaymentTransactionsScreen> {
  final _billingService = BillingService();
  late String _selectedMethod;
  bool _todayOnly = false;

  @override
  void initState() {
    super.initState();
    _selectedMethod = widget.initialMethod;
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = _selectedMethod == 'Online'
        ? const Color(0xFF2563EB)
        : AppTheme.successColor;

    return Scaffold(
      appBar: AppBar(title: Text('$_selectedMethod Payments')),
      body: StreamBuilder<List<SaleTransaction>>(
        stream: _billingService.watchSales(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final now = DateTime.now();
          final allRows = <_PaymentRow>[];
          for (final sale in snapshot.data ?? []) {
            for (final entry in sale.payments) {
              if (entry.method == _selectedMethod && entry.amount > 0.005) {
                allRows.add(_PaymentRow(sale: sale, entry: entry));
              }
            }
          }
          allRows.sort((a, b) => b.entry.paidAt.compareTo(a.entry.paidAt));

          final todayTotal = allRows
              .where((r) => Formatters.isSameDay(r.entry.paidAt, now))
              .fold<double>(0.0, (sum, r) => sum + r.entry.amount);
          final allTimeTotal = allRows.fold<double>(
            0.0,
            (sum, r) => sum + r.entry.amount,
          );

          final displayed = _todayOnly
              ? allRows
                    .where((r) => Formatters.isSameDay(r.entry.paidAt, now))
                    .toList()
              : allRows;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment<String>(
                      value: 'Online',
                      icon: Icon(Icons.qr_code_2_rounded),
                      label: Text('Online'),
                    ),
                    ButtonSegment<String>(
                      value: 'Cash',
                      icon: Icon(Icons.payments_outlined),
                      label: Text('Cash'),
                    ),
                  ],
                  selected: {_selectedMethod},
                  onSelectionChanged: (sel) {
                    setState(() => _selectedMethod = sel.first);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Today's $_selectedMethod",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                Formatters.currency(todayTotal),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 36,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'All-Time $_selectedMethod',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                Formatters.currency(allTimeTotal),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    FilterChip(
                      label: Text('All Time (${allRows.length})'),
                      selected: !_todayOnly,
                      onSelected: (_) => setState(() => _todayOnly = false),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Today Only'),
                      selected: _todayOnly,
                      onSelected: (_) => setState(() => _todayOnly = true),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: displayed.isEmpty
                    ? EmptyState(
                        icon: _selectedMethod == 'Online'
                            ? Icons.qr_code_2_rounded
                            : Icons.payments_outlined,
                        title: 'No $_selectedMethod payments yet',
                        subtitle:
                            'Payments received via $_selectedMethod will appear here with customer names.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: displayed.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final row = displayed[index];
                          return Card(
                            child: ListTile(
                              onTap: () {
                                showDialog<void>(
                                  context: context,
                                  builder: (_) =>
                                      SleekBillReceiptDialog(sale: row.sale),
                                );
                              },
                              leading: CircleAvatar(
                                backgroundColor: accentColor.withValues(
                                  alpha: 0.12,
                                ),
                                child: Icon(
                                  _selectedMethod == 'Online'
                                      ? Icons.qr_code_2_rounded
                                      : Icons.payments_outlined,
                                  color: accentColor,
                                ),
                              ),
                              title: Text(
                                row.sale.customerName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${row.sale.billNumber} • ${Formatters.dateTime(row.entry.paidAt)}',
                              ),
                              trailing: Text(
                                Formatters.currency(row.entry.amount),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: accentColor,
                                ),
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
    );
  }
}
