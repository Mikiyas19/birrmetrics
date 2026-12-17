import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:birrmetrics/features/budget/presentation/providers/budget_provider.dart';
import 'package:birrmetrics/features/categories/presentation/providers/category_providers.dart';
import 'package:birrmetrics/features/debts/presentation/providers/debt_providers.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_data_revision_provider.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_refresh_provider.dart';
import 'package:birrmetrics/routing/app_routes.dart';

class AppShell extends ConsumerWidget {
  static const _tabRoutes = [
    AppRoutes.dashboard,
    AppRoutes.expenses,
    AppRoutes.debts,
    AppRoutes.insights,
    AppRoutes.settings,
  ];

  final Widget child;

  const AppShell({super.key, required this.child});

  void _navigateToIndex(BuildContext context, int index) {
    context.go(_tabRoutes[index]);
  }

  void _handleSwipe(BuildContext context, int currentIndex, double velocity) {
    if (velocity.abs() < 300) return;

    final nextIndex = currentIndex + (velocity < 0 ? 1 : -1);
    if (nextIndex >= 0 && nextIndex < _tabRoutes.length) {
      _navigateToIndex(context, nextIndex);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(budgetProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(insightDataRevisionProvider, (previous, next) {
      if (previous != next) requestInsightRefresh(ref);
    });
    ref.listen(expensesProvider, (previous, next) {
      if (next.list is AsyncData && previous?.list != next.list) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(debtsProvider, (previous, next) {
      if (next.allDebts is AsyncData && previous?.allDebts != next.allDebts) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(categoriesProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(insightsProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });

    final String location = GoRouterState.of(context).uri.path;
    final currentIndex = _tabRoutes.indexWhere(
      (route) => route != AppRoutes.dashboard && location.startsWith(route),
    );
    final selectedIndex = currentIndex == -1 ? 0 : currentIndex;

    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) => _handleSwipe(
            context,
            selectedIndex,
            details.primaryVelocity ?? 0,
          ),
          child: child,
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            _navigateToIndex(context, index);
          },
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Dashboard'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Expenses'),
            NavigationDestination(
                icon: Icon(Icons.swap_horiz_outlined),
                selectedIcon: Icon(Icons.swap_horiz),
                label: 'Debts'),
            NavigationDestination(
                icon: Icon(Icons.lightbulb_outline),
                selectedIcon: Icon(Icons.lightbulb),
                label: 'Insights'),
            NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings'),
          ],
        ),
      ),
    );
  }
}
