import 'package:flutter/material.dart';
import '../models/store_profile.dart';
import '../services/store_profile_service.dart';
import 'billing/billing_screen.dart';
import 'customers/customers_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'inventory/inventory_screen.dart';
import 'products/products_screen.dart';
import 'sales/sales_screen.dart';
import 'settings/settings_screen.dart';

/// Main navigation shell shown after the user signs in.
/// Uses a bottom NavigationBar + Customers & Settings icons on mobile,
/// and a 7-item NavigationRail sidebar on web/wide screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _profileService = StoreProfileService();
  int _selectedIndex = 0;

  static const _titles = [
    'Dashboard',
    'Products',
    'Inventory',
    'Billing',
    'Sales History',
    'Customers',
    'Settings',
  ];

  void _openMobileSettings() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StoreProfile>(
      stream: _profileService.watchProfile(),
      builder: (context, profileSnap) {
        final profile = profileSnap.data;
        final shopTitle =
            (profile != null && profile.shopName.trim().isNotEmpty)
            ? profile.shopName
            : 'Mini Store Manager';
        final isWideScreen = MediaQuery.sizeOf(context).width >= 800;

        if (!isWideScreen) {
          return Scaffold(
            appBar: AppBar(
              title: Text(
                _selectedIndex == 0 ? shopTitle : _titles[_selectedIndex],
              ),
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
                  tooltip: 'Settings',
                  onPressed: _openMobileSettings,
                  icon: const Icon(Icons.settings_outlined),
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

        // Web / Desktop layout with persistent 7-item NavigationRail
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
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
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
                  NavigationRailDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded),
                    label: Text('Settings'),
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
                        if (profile != null && profile.email.isNotEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                profile.email,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ),
                        IconButton(
                          tooltip: 'Settings',
                          onPressed: () => setState(() => _selectedIndex = 6),
                          icon: const Icon(Icons.settings_outlined),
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
      },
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
      case 6:
        return const SettingsScreen(showAppBar: false);
      default:
        return DashboardScreen(
          onNavigateTab: (index) => setState(() => _selectedIndex = index),
        );
    }
  }
}
