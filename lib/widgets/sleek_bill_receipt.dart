import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/sale_transaction.dart';
import '../models/store_profile.dart';
import '../services/bill_pdf_service.dart';
import '../services/store_profile_service.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';

/// Sleek thermal/retail-style invoice dialog modeled after standard Indian GST bills.
/// Supports Share PDF, Print Bill, and optional Edit / Delete actions.
class SleekBillReceiptDialog extends StatefulWidget {
  final SaleTransaction sale;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const SleekBillReceiptDialog({
    super.key,
    required this.sale,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<SleekBillReceiptDialog> createState() => _SleekBillReceiptDialogState();
}

class _SleekBillReceiptDialogState extends State<SleekBillReceiptDialog> {
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  bool _isBusy = false;

  String _shortDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = _months[dt.month - 1];
    return '$day - $month - ${dt.year}';
  }

  Future<void> _handleSharePdf() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await BillPdfService.shareBillPdf(widget.sale);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not share PDF: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handlePrint() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await BillPdfService.printBill(widget.sale);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not print bill: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final user = FirebaseAuth.instance.currentUser;
    final totalQtyCount = sale.items.length;

    return StreamBuilder<StoreProfile>(
      stream: StoreProfileService().watchProfile(),
      builder: (context, profileSnap) {
        final profile = profileSnap.data;
        final shopName =
            (profile != null && profile.shopName.trim().isNotEmpty)
            ? profile.shopName.trim().toUpperCase()
            : ((user?.displayName != null &&
                      user!.displayName!.trim().isNotEmpty)
                  ? user.displayName!.trim().toUpperCase()
                  : 'MINI STORE MANAGER');
        final shopPhone = profile?.phone.trim() ?? '';
        final shopEmail = (profile?.email.trim().isNotEmpty ?? false)
            ? profile!.email.trim()
            : (user?.email ?? '');

        return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Paid / Unpaid banner + optional Edit/Delete actions
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: sale.isPaid
                      ? AppTheme.successColor.withValues(alpha: 0.12)
                      : const Color(0xFF0284C7).withValues(alpha: 0.14),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: sale.isPaid
                            ? AppTheme.successColor
                            : const Color(0xFF0284C7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        sale.isDuePayment
                            ? 'DUES PAID • ${sale.paymentMethod.toUpperCase()}'
                            : (sale.isPaid
                                  ? 'PAID • ${sale.paymentMethod.toUpperCase()}'
                                  : sale.statusLabel),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.onEdit != null)
                          IconButton(
                            tooltip: 'Edit Bill',
                            onPressed: () {
                              Navigator.pop(context);
                              widget.onEdit!();
                            },
                            icon: const Icon(Icons.edit_outlined, size: 20),
                          ),
                        if (widget.onDelete != null)
                          IconButton(
                            tooltip: 'Delete Bill',
                            onPressed: () {
                              Navigator.pop(context);
                              widget.onDelete!();
                            },
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: AppTheme.errorColor,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      shopName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    if (shopPhone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Ph: $shopPhone',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                    if (shopEmail.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        shopEmail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bill No: ${sale.billNumber}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                sale.customerPhone.isNotEmpty
                                    ? 'Customer: ${sale.customerName} (${sale.customerPhone})'
                                    : 'Customer: ${sale.customerName}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Date: ${_shortDate(sale.createdAt)}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Time: ${Formatters.time(sale.createdAt)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const _DashedDivider(),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 26,
                            child: Text(
                              'SN',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: Text(
                              'Item',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 50,
                            child: Text(
                              'Qty',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 58,
                            child: Text(
                              'Price',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(
                              'Amt',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _DashedDivider(),
                    const SizedBox(height: 6),
                    ...sale.items.asMap().entries.map((entry) {
                      final sn = entry.key + 1;
                      final item = entry.value;
                      final taxLabel = item.taxPercent > 0
                          ? ' (${Formatters.quantity(item.taxPercent)}% Tax)'
                          : '';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 26,
                              child: Text(
                                '$sn',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: Text(
                                '${item.name}$taxLabel',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            SizedBox(
                              width: 50,
                              child: Text(
                                '${Formatters.quantity(item.quantity)} ${item.unit}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            SizedBox(
                              width: 58,
                              child: Text(
                                item.originalPrice.toStringAsFixed(2),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            SizedBox(
                              width: 64,
                              child: Text(
                                item.lineTotal.toStringAsFixed(2),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    const _DashedDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Subtotal',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          Text(
                            '$totalQtyCount item${totalQtyCount == 1 ? '' : 's'}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(width: 24),
                          Text(
                            Formatters.currency(sale.subtotal),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (sale.discountAmount > 0 ||
                        sale.taxSummary.isNotEmpty) ...[
                      const _DashedDivider(),
                      const SizedBox(height: 6),
                    ],
                    if (sale.discountAmount > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            const Text(
                              'Discount',
                              style: TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(width: 24),
                            SizedBox(
                              width: 78,
                              child: Text(
                                '-${sale.discountAmount.toStringAsFixed(2)}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.successColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ...sale.taxSummary.entries.map(
                      (e) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(e.key, style: const TextStyle(fontSize: 12.5)),
                            const SizedBox(width: 24),
                            SizedBox(
                              width: 78,
                              child: Text(
                                e.value.toStringAsFixed(2),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const _DashedDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'TOTAL',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            Formatters.currency(sale.totalAmount),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!sale.isPaid && sale.paidAmount > 0.005) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Paid',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.successColor,
                            ),
                          ),
                          Text(
                            Formatters.currency(sale.paidAmount),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.successColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Balance Due',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.errorColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            Formatters.currency(sale.pendingAmount),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.errorColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    const _DashedDivider(),
                    const SizedBox(height: 12),
                    const Text(
                      'Thank You',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isBusy ? null : _handleSharePdf,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.share_rounded, size: 18),
                            label: const Text('Share PDF'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isBusy ? null : _handlePrint,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text('Print'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: _isBusy ? null : () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const dashWidth = 4.0;
        const dashSpace = 3.0;
        final dashCount =
            (constraints.constrainWidth() / (dashWidth + dashSpace)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            dashCount,
            (_) => Container(
              width: dashWidth,
              height: 1,
              color: Colors.grey.shade500,
            ),
          ),
        );
      },
    );
  }
}
