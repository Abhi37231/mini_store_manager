import 'package:flutter/material.dart';
import '../../models/product.dart';
import '../../services/product_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/empty_state.dart';

enum _StockFilter { all, lowStock, outOfStock }

/// Displays live inventory levels, low-stock alerts, and quick stock updates.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _productService = ProductService();
  _StockFilter _filter = _StockFilter.all;

  Future<void> _changeStock(Product product, double newQuantity) async {
    if (newQuantity < 0) return;
    final cleanQty = double.parse(newQuantity.toStringAsFixed(3));
    try {
      await _productService.updateStock(product.id, cleanQty);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update stock: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _showExactStockDialog(Product product) async {
    final controller = TextEditingController(
      text: Formatters.quantity(product.quantity),
    );
    final formKey = GlobalKey<FormState>();

    final newQuantity = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Update Stock: ${product.name}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Available Quantity (${product.unit})',
              prefixIcon: const Icon(Icons.inventory_outlined),
            ),
            validator: (value) {
              final parsed = double.tryParse(value?.trim() ?? '');
              if (parsed == null || parsed < 0) {
                return 'Enter 0 or a positive number';
              }
              return null;
            },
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
                Navigator.pop(context, double.parse(controller.text.trim()));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newQuantity != null) {
      await _changeStock(product, newQuantity);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${product.name} stock updated to ${Formatters.quantity(newQuantity)} ${product.unit}.',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Product>>(
      stream: _productService.watchProducts(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load inventory',
            subtitle: snapshot.error.toString(),
          );
        }

        final products = snapshot.data ?? [];
        if (products.isEmpty) {
          return const EmptyState(
            icon: Icons.warehouse_outlined,
            title: 'No inventory items',
            subtitle: 'Add products in the Products tab to track stock here.',
          );
        }

        final lowStockCount = products.where((p) => p.isLowStock).length;
        final outOfStockCount = products.where((p) => p.isOutOfStock).length;

        final filtered = products.where((p) {
          switch (_filter) {
            case _StockFilter.all:
              return true;
            case _StockFilter.lowStock:
              return p.isLowStock;
            case _StockFilter.outOfStock:
              return p.isOutOfStock;
          }
        }).toList();

        return Column(
          children: [
            if (lowStockCount > 0 || outOfStockCount > 0)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.warningColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppTheme.warningColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$lowStockCount low-stock • $outOfStockCount out-of-stock items need attention.',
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  FilterChip(
                    label: Text('All (${products.length})'),
                    selected: _filter == _StockFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _StockFilter.all),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('Low Stock ($lowStockCount)'),
                    selected: _filter == _StockFilter.lowStock,
                    onSelected: (_) =>
                        setState(() => _filter = _StockFilter.lowStock),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('Out of Stock ($outOfStockCount)'),
                    selected: _filter == _StockFilter.outOfStock,
                    onSelected: (_) =>
                        setState(() => _filter = _StockFilter.outOfStock),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const EmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'All clear!',
                      subtitle: 'No products match this stock filter.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final product = filtered[index];
                        return _InventoryTile(
                          product: product,
                          onDecrement: product.quantity > 0
                              ? () => _changeStock(
                                  product,
                                  (product.quantity - 1).clamp(0.0, double.infinity),
                                )
                              : null,
                          onIncrement: () =>
                              _changeStock(product, product.quantity + 1),
                          onTapQuantity: () => _showExactStockDialog(product),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _InventoryTile extends StatelessWidget {
  final Product product;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onTapQuantity;

  const _InventoryTile({
    required this.product,
    required this.onDecrement,
    required this.onIncrement,
    required this.onTapQuantity,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = product.isOutOfStock
        ? AppTheme.errorColor
        : product.isLowStock
        ? AppTheme.warningColor
        : AppTheme.successColor;

    final statusText = product.isOutOfStock
        ? 'Out of stock'
        : product.isLowStock
        ? 'Low stock'
        : 'In stock';

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${product.category} • $statusText',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Decrease stock',
              onPressed: onDecrement,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            InkWell(
              onTap: onTapQuantity,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${Formatters.quantity(product.quantity)} ${product.unit}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Increase stock',
              onPressed: onIncrement,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
