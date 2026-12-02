import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_theme.dart';
import '../../models/notification_item.dart';
import '../../models/order.dart';
import '../../services/cart_store.dart';
import '../../services/notification_store.dart';
import '../../services/push_notification_service.dart';
import '../../services/sales_data_store.dart';
import '../../widgets/app_bottom_nav.dart';

import '../cart/cart_checkout_sheet.dart';
import '../credit/credit_screen.dart';
import '../dashboard/dashboard_section.dart';
import '../inventory/inventory_screen.dart';
import '../notifications/notifications_screen.dart';
import '../orders/orders_screen.dart';
import '../orders/transactions_screen.dart';
import '../profile/profile_screen.dart';
import '../scan/scan_screen.dart';
import 'home_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  static const int homeTab = 0;
  static const int inventoryTab = 1;
  static const int scanTab = 2;
  static const int dashboardTab = 3;
  static const int profileTab = 4;

  /// Lets covered routes (e.g. Checkout) switch tab after popUntil.
  static void Function(int index)? requestTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = MainShell.homeTab;
  int _coveringRoutes = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _ordersSubscription;

  @override
  void initState() {
    super.initState();

    MainShell.requestTab = _onTabSelected;
    CartStore.instance.onOpenCartRequested = _openCart;
    _ordersSubscription = SalesDataStore.instance
        .watchCurrentYearOrders()
        .listen(
          (snapshot) {
            unawaited(
              NotificationStore.instance.updateOrders(
                snapshot.docs.map(
                  (doc) => StoreOrder.fromFirestore(doc.id, doc.data()),
                ),
                isFromCache: snapshot.metadata.isFromCache,
              ),
            );
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint('[MainShell] shared orders feed failed: $error');
          },
        );

    PushNotificationService.instance.onNotificationOpened =
        _handleNotificationOpen;

    final pending = PushNotificationService.instance.consumePendingOpen();

    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleNotificationOpen(pending);
        }
      });
    }
  }

  @override
  void dispose() {
    if (MainShell.requestTab == _onTabSelected) {
      MainShell.requestTab = null;
    }
    CartStore.instance.onOpenCartRequested = null;
    PushNotificationService.instance.onNotificationOpened = null;
    final ordersSubscription = _ordersSubscription;
    if (ordersSubscription != null) unawaited(ordersSubscription.cancel());
    super.dispose();
  }

  Future<void> _pushRoute(Widget screen) async {
    if (!mounted) return;

    setState(() {
      _coveringRoutes++;
    });

    try {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => screen));
    } finally {
      if (mounted) {
        setState(() {
          _coveringRoutes--;
        });
      }
    }
  }

  void _openCart() {
    if (!mounted) return;
    CartCheckoutSheet.show(context);
  }

  Widget _cartAction() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;

    return ListenableBuilder(
      listenable: CartStore.instance,
      builder: (context, _) {
        final count = CartStore.instance.itemCount;
        return Semantics(
          button: true,
          label: count == 0 ? 'Open cart' : 'Open cart, $count items',
          child: SizedBox(
            width: AppBottomNav.cartButtonSize,
            height: AppBottomNav.cartButtonSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Material(
                  color: sari.accentAmber,
                  shape: const CircleBorder(),
                  elevation: theme.brightness == Brightness.dark ? 0 : 4,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _openCart,
                    child: const SizedBox(
                      width: AppBottomNav.cartButtonSize,
                      height: AppBottomNav.cartButtonSize,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: Icon(
                        Icons.shopping_cart_outlined,
                        color: sari.onAccentAmber,
                        size: 22,
                      ),
                    ),
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sari.danger,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sari.navBarBackground,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: GoogleFonts.outfit(
                          color: scheme.onError,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openNotifications() {
    _pushRoute(NotificationsScreen(onOpenRelated: _onNotifRelated));
  }

  void _onTabSelected(int index) {
    if (index < MainShell.homeTab || index > MainShell.profileTab) {
      return;
    }

    if (_currentIndex == index) return;

    setState(() {
      _currentIndex = index;
    });
  }

  void _handleNotificationOpen(NotificationType type) {
    if (!mounted) return;

    switch (type) {
      case NotificationType.lowStock:
      case NotificationType.outOfStock:
      case NotificationType.inventory:
        _onTabSelected(MainShell.inventoryTab);
        break;

      case NotificationType.payment:
      case NotificationType.orderReady:
        _onTabSelected(MainShell.profileTab);
        _pushRoute(const OrdersScreen());
        break;
      case NotificationType.transaction:
        _onTabSelected(MainShell.profileTab);
        _pushRoute(const TransactionsScreen());
        break;

      case NotificationType.creditOverdue:
        _onTabSelected(MainShell.profileTab);
        _pushRoute(const CreditScreen());
        break;
    }
  }

  void _onNotifRelated(NotificationType type) {
    if (type == NotificationType.lowStock ||
        type == NotificationType.outOfStock ||
        type == NotificationType.inventory) {
      _onTabSelected(MainShell.inventoryTab);
    } else {
      _handleNotificationOpen(type);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentIndex == MainShell.homeTab,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && mounted) {
          _onTabSelected(MainShell.homeTab);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            IndexedStack(
              index: _currentIndex,
              children: [
                HomeScreen(
                  onOpenCart: _openCart,
                  onOpenNotif: _openNotifications,
                ),
                const InventoryScreen(),
                ScanScreen(
                  onOpenCart: _openCart,
                  isActive:
                      _currentIndex == MainShell.scanTab &&
                      _coveringRoutes == 0,
                ),
                DashboardSection(
                  isActive: _currentIndex == MainShell.dashboardTab,
                ),
                const ProfileScreen(),
              ],
            ),
            Positioned(
              right: 20,
              bottom:
                  AppBottomNav.systemBottomInset(context) +
                  AppBottomNav.bottomPadding +
                  AppBottomNav.barHeight +
                  AppBottomNav.clearGap,
              child: _cartAction(),
            ),
          ],
        ),
        bottomNavigationBar: AppBottomNav(
          currentIndex: _currentIndex,
          onTap: _onTabSelected,
        ),
      ),
    );
  }
}
