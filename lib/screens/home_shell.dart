import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'billing/billing_screen.dart';
import 'customers/customers_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'inventory/inventory_screen.dart';
import 'products/products_screen.dart';
import 'sales/sales_screen.dart';

/// Main navigation shell shown after the user signs in.
/// Uses a bottom NavigationBar + Customers button on mobile,
/// and a 6-item NavigationRail sidebar on web/wide screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _authService = AuthService();
  int _selectedIndex = 0;

  static const _titles = [
    'Dashboard',
    'Products',
    'Inventory',
    'Billing',
    'Sales History',
    'Customers',
  ];

  Future<void> _confirmSignOut() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      await _authService.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    final shopTitle =
        (user?.displayName != null && user!.displayName!.isNotEmpty)
        ? user.displayName!
        : _titles[_selectedIndex];
    final isWideScreen = MediaQuery.sizeOf(context).width >= 800;

    if (!isWideScreen) {
      // Mobile app layout with 5 bottom tabs + Customers action in AppBar
      return Scaffold(
        appBar: AppBar(
          title: Text(_selectedIndex == 0 ? shopTitle : _titles[_selectedIndex]),
          actions: [
            IconButton(
              tooltip: 'Customers & Pending Bills',
              onPressed: () => setState(() => _selectedIndex = 5),
              icon: Icon(
                _selectedIndex == 5
                    ? Icons.people_rounded
                    : Icons.people_outline_rounded,
                color: _selectedIndex == 5
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
            IconButton(
              tooltip: 'Sign Out',
              onPressed: _confirmSignOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: _buildBody(),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex > 4 ? 0 : _selectedIndex,
          onDestinationSelected: (index) {
            setState(() => _selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse_rounded),
              label: 'Stock',
            ),
            NavigationDestination(
              icon: Icon(Icons.point_of_sale_outlined),
              selectedIcon: Icon(Icons.point_of_sale_rounded),
              label: 'Billing',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Sales',
            ),
          ],
        ),
      );
    }

    // Web / Desktop layout with persistent 6-item NavigationRail
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: MediaQuery.sizeOf(context).width >= 1100,
            backgroundColor: Colors.white,
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.storefront_rounded,
                    size: 28,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  if (MediaQuery.sizeOf(context).width >= 1100) ...[
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        shopTitle,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton(
                    tooltip: 'Sign Out',
                    onPressed: _confirmSignOut,
                    icon: const Icon(Icons.logout_rounded),
                  ),
                ),
              ),
            ),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: Text('Dashboard'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2_rounded),
                label: Text('Products'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.warehouse_outlined),
                selectedIcon: Icon(Icons.warehouse_rounded),
                label: Text('Stock'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.point_of_sale_outlined),
                selectedIcon: Icon(Icons.point_of_sale_rounded),
                label: Text('Billing'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: Text('Sales'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.people_outline_rounded),
                selectedIcon: Icon(Icons.people_rounded),
                label: Text('Customers'),
              ),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(
            child: Column(
              children: [
                AppBar(
                  title: Text(_titles[_selectedIndex]),
                  actions: [
                    if (user?.email != null)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Text(
                            user!.email!,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Sign Out',
                      onPressed: _confirmSignOut,
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: _buildBody(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return DashboardScreen(
          onNavigateTab: (index) => setState(() => _selectedIndex = index),
        );
      case 1:
        return const ProductsScreen();
      case 2:
        return const InventoryScreen();
      case 3:
        return const BillingScreen();
      case 4:
        return const SalesScreen();
      case 5:
        return const CustomersScreen();
      default:
        return DashboardScreen(
          onNavigateTab: (index) => setState(() => _selectedIndex = index),
        );
    }
  }
}
