import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_store_manager/models/product.dart';
import 'package:mini_store_manager/utils/formatters.dart';
import 'package:mini_store_manager/widgets/summary_card.dart';

void main() {
  test('Product stock status helpers work accurately', () {
    const outOfStock = Product(
      id: '1',
      name: 'Rice',
      category: 'Groceries',
      price: 100,
      quantity: 0,
      unit: 'kg',
    );
    const lowStock = Product(
      id: '2',
      name: 'Milk',
      category: 'Dairy & Bakery',
      price: 55,
      quantity: 4,
      unit: 'L',
    );
    const healthyStock = Product(
      id: '3',
      name: 'Tea',
      category: 'Beverages',
      price: 120,
      quantity: 15,
      unit: 'pack',
    );

    expect(outOfStock.isOutOfStock, isTrue);
    expect(outOfStock.isLowStock, isFalse);

    expect(lowStock.isOutOfStock, isFalse);
    expect(lowStock.isLowStock, isTrue);

    expect(healthyStock.isOutOfStock, isFalse);
    expect(healthyStock.isLowStock, isFalse);
  });

  test('Formatters format currency, quantity, and compare dates correctly', () {
    expect(Formatters.currency(150.5), '₹150.50');
    expect(Formatters.quantity(12.0), '12');
    expect(Formatters.quantity(0.5), '0.5');
    expect(Formatters.quantity(1.25), '1.25');
    expect(
      Formatters.isSameDay(
        DateTime(2026, 12, 7, 9, 30),
        DateTime(2026, 12, 7, 21, 15),
      ),
      isTrue,
    );
    expect(
      Formatters.isSameDay(
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 8),
      ),
      isFalse,
    );
  });

  testWidgets('SummaryCard renders title and value', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SummaryCard(
            title: "Today's Sales",
            value: '₹500.00',
            icon: Icons.currency_rupee_rounded,
            color: Colors.green,
          ),
        ),
      ),
    );

    expect(find.text("Today's Sales"), findsOneWidget);
    expect(find.text('₹500.00'), findsOneWidget);
  });
}
