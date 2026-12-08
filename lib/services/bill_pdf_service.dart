import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/sale_transaction.dart';
import '../services/store_profile_service.dart';
import '../utils/formatters.dart';

/// Generates a Sleek Bill PDF matching the on-screen receipt,
/// and handles native Share PDF and Print actions on Android & Web.
class BillPdfService {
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

  static String _shortDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = _months[dt.month - 1];
    return '$day - $month - ${dt.year}';
  }

  static Future<Uint8List> buildPdf(SaleTransaction sale) async {
    final profile = await StoreProfileService().getProfile();
    final shopName = profile.shopName.trim().isNotEmpty
        ? profile.shopName.trim().toUpperCase()
        : 'MINI STORE MANAGER';
    final shopPhone = profile.phone.trim();
    final shopEmail = profile.email.trim();

    final pdf = pw.Document();
    final statusText = sale.isDuePayment
        ? 'DUES PAID - ${sale.paymentMethod.toUpperCase()}'
        : (sale.isPaid
              ? 'PAID - ${sale.paymentMethod.toUpperCase()}'
              : sale.statusLabel);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: pw.BoxDecoration(
                    color: sale.isPaid ? PdfColors.green700 : PdfColors.blue700,
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                  child: pw.Text(
                    statusText,
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                shopName,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (shopPhone.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  'Ph: $shopPhone',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 9.5,
                    color: PdfColors.grey800,
                  ),
                ),
              ],
              if (shopEmail.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  shopEmail,
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 9.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
              pw.SizedBox(height: 12),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Bill No: ${sale.billNumber}',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          sale.customerPhone.isNotEmpty
                              ? 'Customer: ${sale.customerName} (${sale.customerPhone})'
                              : 'Customer: ${sale.customerName}',
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'Date: ${_shortDate(sale.createdAt)}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Time: ${Formatters.time(sale.createdAt)}',
                        style: const pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Row(
                  children: [
                    pw.SizedBox(
                      width: 24,
                      child: pw.Text(
                        'SN',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.Expanded(
                      flex: 4,
                      child: pw.Text(
                        'Item',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(
                      width: 48,
                      child: pw.Text(
                        'Qty',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(
                      width: 55,
                      child: pw.Text(
                        'Price',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(
                      width: 60,
                      child: pw.Text(
                        'Amt',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 4),
              ...sale.items.asMap().entries.map((entry) {
                final sn = entry.key + 1;
                final item = entry.value;
                final taxLabel = item.taxPercent > 0
                    ? ' (${Formatters.quantity(item.taxPercent)}% Tax)'
                    : '';
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3),
                  child: pw.Row(
                    children: [
                      pw.SizedBox(
                        width: 24,
                        child: pw.Text(
                          '$sn',
                          style: const pw.TextStyle(fontSize: 9.5),
                        ),
                      ),
                      pw.Expanded(
                        flex: 4,
                        child: pw.Text(
                          '${item.name}$taxLabel',
                          style: const pw.TextStyle(fontSize: 9.5),
                        ),
                      ),
                      pw.SizedBox(
                        width: 48,
                        child: pw.Text(
                          '${Formatters.quantity(item.quantity)} ${item.unit}',
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(fontSize: 9.5),
                        ),
                      ),
                      pw.SizedBox(
                        width: 55,
                        child: pw.Text(
                          item.originalPrice.toStringAsFixed(2),
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(fontSize: 9.5),
                        ),
                      ),
                      pw.SizedBox(
                        width: 60,
                        child: pw.Text(
                          item.lineTotal.toStringAsFixed(2),
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(fontSize: 9.5),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              pw.SizedBox(height: 4),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Subtotal (${sale.items.length} item${sale.items.length == 1 ? '' : 's'})',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.Text(
                    'Rs. ${sale.subtotal.toStringAsFixed(2)}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (sale.discountAmount > 0) ...[
                pw.SizedBox(height: 3),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Discount',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      '-Rs. ${sale.discountAmount.toStringAsFixed(2)}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ],
              ...sale.taxSummary.entries.map(
                (e) => pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 3),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(e.key, style: const pw.TextStyle(fontSize: 10)),
                      pw.Text(
                        'Rs. ${e.value.toStringAsFixed(2)}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Divider(borderStyle: pw.BorderStyle.dashed),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'TOTAL',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'Rs. ${sale.totalAmount.toStringAsFixed(2)}',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (!sale.isPaid && sale.paidAmount > 0.005) ...[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Paid', style: const pw.TextStyle(fontSize: 10)),
                    pw.Text(
                      'Rs. ${sale.paidAmount.toStringAsFixed(2)}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
                pw.SizedBox(height: 2),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Balance Due',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'Rs. ${sale.pendingAmount.toStringAsFixed(2)}',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
              pw.Divider(borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 10),
              pw.Text(
                'Thank You',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  /// Opens the native print preview / print dialog for this bill.
  static Future<void> printBill(SaleTransaction sale) async {
    await Printing.layoutPdf(
      name: '${sale.billNumber}.pdf',
      onLayout: (_) => buildPdf(sale),
    );
  }

  /// Generates the bill PDF and opens the native Share sheet (or browser download on Web).
  static Future<void> shareBillPdf(SaleTransaction sale) async {
    final bytes = await buildPdf(sale);
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${sale.billNumber}.pdf',
    );
  }

  /// Generates and shares (or prints) a Customer Account Statement PDF for a date range & bill type filter.
  static Future<void> shareCustomerStatementPdf({
    required String customerName,
    required String customerPhone,
    required List<SaleTransaction> bills,
    String filterLabel = 'All Bills',
    double? overallPending,
    DateTime? fromDate,
    DateTime? toDate,
    bool printInstead = false,
  }) async {
    final profile = await StoreProfileService().getProfile();
    final shopName = profile.shopName.trim().isNotEmpty
        ? profile.shopName.trim().toUpperCase()
        : 'MINI STORE MANAGER';
    final shopPhone = profile.phone.trim();
    final shopEmail = profile.email.trim();

    final purchaseBills = bills.where((b) => !b.isDuePayment).toList();
    final duePaymentBills = bills.where((b) => b.isDuePayment).toList();

    final totalBilled = purchaseBills.fold<double>(
      0.0,
      (s, b) => s + b.totalAmount,
    );
    final paidTotal =
        purchaseBills.fold<double>(0.0, (s, b) => s + b.paidAmount) +
        duePaymentBills.fold<double>(0.0, (s, b) => s + b.totalAmount);
    final pendingTotal =
        overallPending ?? (totalBilled - paidTotal).clamp(0.0, double.infinity);
    final filteredSum = bills.fold<double>(0.0, (s, b) => s + b.totalAmount);

    final periodLabel = (fromDate != null && toDate != null)
        ? '${_shortDate(fromDate)} to ${_shortDate(toDate)}'
        : 'All Time';

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(
            shopName,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          if (shopPhone.isNotEmpty || shopEmail.isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              [
                if (shopPhone.isNotEmpty) 'Ph: $shopPhone',
                if (shopEmail.isNotEmpty) shopEmail,
              ].join('  |  '),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 4),
          pw.Text(
            'CUSTOMER STATEMENT (${filterLabel.toUpperCase()})',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Customer: $customerName',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (customerPhone.isNotEmpty)
                    pw.Text(
                      'Mobile: $customerPhone',
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Generated: ${_shortDate(DateTime.now())}',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                  pw.Text(
                    'Period: $periodLabel',
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Divider(),
          if (filterLabel == 'All Bills')
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Total Billed: Rs. ${totalBilled.toStringAsFixed(2)}'),
                pw.Text('Paid: Rs. ${paidTotal.toStringAsFixed(2)}'),
                pw.Text(
                  'Pending: Rs. ${pendingTotal.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            )
          else
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  '$filterLabel (${bills.length}): Rs. ${filteredSum.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'Overall Pending: Rs. ${pendingTotal.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.SizedBox(
                width: 85,
                child: pw.Text(
                  'Bill No',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  'Date',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(
                width: 110,
                child: pw.Text(
                  'Status',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(
                width: 90,
                child: pw.Text(
                  'Amount',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
            ],
          ),
          pw.Divider(),
          ...bills.map(
            (b) => pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              child: pw.Row(
                children: [
                  pw.SizedBox(width: 85, child: pw.Text(b.billNumber)),
                  pw.Expanded(child: pw.Text(_shortDate(b.createdAt))),
                  pw.SizedBox(
                    width: 110,
                    child: pw.Text(
                      b.isDuePayment
                          ? 'DUES PAID (${b.paymentMethod})'
                          : (b.isPaid
                                ? 'PAID (${b.paymentMethod})'
                                : (b.isPartiallyPaid
                                      ? 'PARTIAL (Due ${b.pendingAmount.toStringAsFixed(0)})'
                                      : 'UNPAID')),
                    ),
                  ),
                  pw.SizedBox(
                    width: 90,
                    child: pw.Text(
                      'Rs. ${b.totalAmount.toStringAsFixed(2)}',
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
          ),
          pw.Divider(),
          pw.SizedBox(height: 12),
          pw.Text(
            'Thank You',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );

    final safeName = customerName.trim().replaceAll(RegExp(r'\s+'), '_');
    final bytes = await pdf.save();
    if (printInstead) {
      await Printing.layoutPdf(
        name: '${safeName}_statement.pdf',
        onLayout: (_) async => bytes,
      );
    } else {
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${safeName}_statement.pdf',
      );
    }
  }
}
