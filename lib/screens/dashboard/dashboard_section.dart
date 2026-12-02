import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/app_page_header.dart';
import '../../l10n/app_localizations.dart';
import '../../models/order.dart';
import '../../models/product.dart';
import '../../services/product_repository.dart';
import '../../services/sales_data_store.dart';
import '../../services/settings_store.dart';
import '../../services/transactions_service.dart';
import '../../theme/app_theme.dart';
import 'dashboard_metrics.dart';

const _categoryColors = {
  'Canned': Color(0xFF16A34A),
  'Condiments': Color(0xFFEAB308),
  'Household': Color(0xFF0284C7),
  'Beverage': Color(0xFF8B5CF6),
  'Others': Color(0xFFEF4444),
};

/// Full-page dashboard used as a bottom-nav tab.
class DashboardSection extends StatefulWidget {
  const DashboardSection({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<DashboardSection> createState() => _DashboardSectionState();
}

class _DashboardSectionState extends State<DashboardSection> {
  SariColors get sari => context.sari;
  ColorScheme get scheme => Theme.of(context).colorScheme;

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _ordersStream;
  Stream<List<Product>>? _productsStream;
  String? _lastLoggedTotalsKey;

  @override
  void initState() {
    super.initState();
    _ordersStream = SalesDataStore.instance.watchCurrentYearOrders();
    if (widget.isActive) {
      _productsStream = ProductRepository.instance.watchProducts();
    }
  }

  @override
  void didUpdateWidget(covariant DashboardSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && _productsStream == null) {
      _productsStream = ProductRepository.instance.watchProducts();
    } else if (oldWidget.isActive && !widget.isActive) {
      _productsStream = null;
    }
  }

  Future<void> _refreshFromServer() async {
    try {
      await SalesDataStore.instance.retryCurrentYearOrders();
    } catch (error, stackTrace) {
      debugPrint('[DashboardSection] Retry failed: $error\n$stackTrace');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  DateTime? _manilaTime(DateTime? date) =>
      date == null ? null : DashboardMetrics.toManila(date);

  DateTime _manilaNow() => DashboardMetrics.manilaNow();

  @override
  Widget build(BuildContext context) {
    final settings = SettingsStore.instance;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: widget.isActive ? _ordersStream : null,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return RefreshIndicator(
                    color: scheme.primary,
                    onRefresh: _refreshFromServer,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(20),
                      children: [
                        const SizedBox(height: 80),
                        _panel(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.text(
                                  'couldNotLoadDashboard',
                                  values: {'error': '${snapshot.error}'},
                                ),
                                style: GoogleFonts.outfit(
                                  color: sari.danger,
                                  fontSize: 12,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: _refreshFromServer,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.5,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  );
                }

                final now = _manilaNow();
                final orders =
                    snapshot.data!.docs
                        .map(
                          (doc) => StoreOrder.fromFirestore(doc.id, doc.data()),
                        )
                        .where((order) {
                          final createdAt = _manilaTime(order.createdAt);
                          return createdAt != null &&
                              createdAt.year == now.year;
                        })
                        .toList()
                      ..sort(
                        (a, b) =>
                            (_manilaTime(b.createdAt) ?? DateTime.utc(1970))
                                .compareTo(
                                  _manilaTime(a.createdAt) ??
                                      DateTime.utc(1970),
                                ),
                      );
                final isSyncing =
                    snapshot.data!.metadata.isFromCache ||
                    snapshot.data!.metadata.hasPendingWrites;

                return StreamBuilder<List<Product>>(
                  stream: widget.isActive ? _productsStream : null,
                  builder: (context, productsSnapshot) {
                    return RefreshIndicator(
                      color: scheme.primary,
                      onRefresh: _refreshFromServer,
                      child: _buildBody(
                        settings,
                        l10n,
                        locale,
                        orders,
                        now,
                        isSyncing,
                        products: productsSnapshot.data ?? const <Product>[],
                        categoryLookupError: productsSnapshot.error,
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    SettingsStore settings,
    AppLocalizations l10n,
    String locale,
    List<StoreOrder> orders,
    DateTime now,
    bool isSyncing, {
    required List<Product> products,
    Object? categoryLookupError,
  }) {
    final saleOrders = orders.where(DashboardMetrics.countsAsSale).toList();
    final day30 = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 29));
    final metrics = DashboardMetrics.fromOrders(
      orders: orders,
      taxRate: settings.taxRate,
      now: now,
    );

    var revenue30 = 0.0;
    var tx30 = 0;
    for (final o in orders) {
      final when = _manilaTime(o.createdAt);
      if (when == null || when.isBefore(day30)) continue;
      if (!DashboardMetrics.countsAsSale(o)) continue;
      revenue30 += o.total;
      tx30++;
    }
    revenue30 = DashboardMetrics.roundCurrency(revenue30);
    final profit30 = DashboardMetrics.estimatedProfit(revenue30);
    const profitMargin = DashboardMetrics.estimatedProfitMargin * 100;
    final avgSale = tx30 > 0 ? revenue30 / tx30 : 0.0;

    final yearRevenue = List<double>.filled(12, 0);
    final yearProfit = List<double>.filled(12, 0);
    for (final o in saleOrders) {
      final when = _manilaTime(o.createdAt);
      if (when == null || when.year != now.year) continue;
      yearRevenue[when.month - 1] += o.total;
    }
    for (var month = 0; month < yearRevenue.length; month++) {
      yearRevenue[month] = DashboardMetrics.roundCurrency(yearRevenue[month]);
      yearProfit[month] = DashboardMetrics.estimatedProfit(yearRevenue[month]);
    }

    final categoryTotals = DashboardMetrics.salesByCategory(
      orders: saleOrders,
      products: products,
    );
    final categoryEntries = [
      for (final category in DashboardMetrics.salesCategoryOrder)
        if ((categoryTotals[category] ?? 0) > 0)
          MapEntry(category, categoryTotals[category]!),
    ];
    final categorySum = categoryEntries.fold<double>(0, (s, e) => s + e.value);

    final monthSoldQty = <String, int>{};
    final monthSoldRev = <String, double>{};
    for (final o in saleOrders) {
      final when = _manilaTime(o.createdAt);
      if (when == null || when.year != now.year || when.month != now.month) {
        continue;
      }
      for (final item in o.items) {
        final name = (item['name'] ?? 'Item').toString();
        final qty = (item['quantity'] as num?)?.toInt() ?? 0;
        final price = (item['price'] as num?)?.toDouble() ?? 0;
        final sub = (item['subtotal'] as num?)?.toDouble() ?? (price * qty);
        monthSoldQty[name] = (monthSoldQty[name] ?? 0) + qty;
        monthSoldRev[name] = (monthSoldRev[name] ?? 0) + sub;
      }
    }
    final topProducts = monthSoldQty.entries.toList()
      ..sort((a, b) {
        final q = b.value.compareTo(a.value);
        if (q != 0) return q;
        return (monthSoldRev[b.key] ?? 0).compareTo(monthSoldRev[a.key] ?? 0);
      });
    final top5 = topProducts.take(5).toList();

    var cashTotal = 0.0;
    var creditTotal = 0.0;
    var cashTransactions = 0;
    final creditCustomers = <String>{};
    final todayStart = DateTime.utc(now.year, now.month, now.day);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final todayOrders = orders.where((order) {
      final date = _manilaTime(order.createdAt);
      return !order.isVoided &&
          date != null &&
          !date.isBefore(todayStart) &&
          date.isBefore(tomorrow);
    });
    for (final o in todayOrders) {
      if (TransactionsService.isCredit(o.paymentMethod)) {
        creditTotal += o.total;
        final customer = o.customerName.trim().toLowerCase();
        if (customer.isNotEmpty) creditCustomers.add(customer);
      } else {
        cashTotal += o.total;
        cashTransactions++;
      }
    }
    final yearRevenueTotal = DashboardMetrics.totalRevenue(saleOrders);
    final logKey = '${now.year}:$yearRevenueTotal:${saleOrders.length}';
    if (_lastLoggedTotalsKey != logKey) {
      _lastLoggedTotalsKey = logKey;
      debugPrint(
        '[DashboardMetrics] period=${now.year} Asia/Manila '
        'revenuePHP=${yearRevenueTotal.toStringAsFixed(2)} '
        'estimatedProfitPHP='
        '${DashboardMetrics.estimatedProfit(yearRevenueTotal).toStringAsFixed(2)} '
        'orders=${saleOrders.length}',
      );
    }

    final monthLabels = List<String>.generate(
      12,
      (i) => DateFormat('MMM', locale).format(DateTime(now.year, i + 1)),
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        6,
        20,
        AppBottomNav.bodyBottomInset(context),
      ),
      children: [
        AppPageHeader(
          leading: AppPageHeader.iconBadge(
            context: context,
            icon: Icons.bar_chart_rounded,
          ),
          title: l10n.text('dashboard'),
          subtitle: DateFormat('EEEE, MMM d', locale).format(now),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            isSyncing ? 'Syncing...' : 'Synced',
            style: GoogleFonts.outfit(
              color: sari.mutedText,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Compact Sales Today + Transactions Today
        Row(
          children: [
            Expanded(
              child: _compactStat(
                label: l10n.text('salesToday'),
                value: settings.formatMoney(metrics.salesToday),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _compactStat(
                label: 'Transactions Today',
                value: '${metrics.transactionsToday}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // KPI 2x2
        LayoutBuilder(
          builder: (context, constraints) {
            final w = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    title: 'Total Revenue (30D)',
                    value: settings.formatMoney(revenue30),
                    subtitle: '$tx30 total transactions',
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    title: 'Total Profit (30D)',
                    value: settings.formatMoney(profit30),
                    subtitle: 'Estimated (20%)',
                    valueColor: sari.accentAmber,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    title: 'Profit Margin',
                    value: '${profitMargin.toStringAsFixed(0)}%',
                    subtitle: 'Standard estimate',
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    title: 'Avg. Sale Value',
                    value: settings.formatMoney(avgSale),
                    subtitle: 'Per transaction',
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),

        // Revenue & Profit Trend
        Text(
          'Revenue & Profit Trend (current year)',
          style: GoogleFonts.outfit(
            color: scheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        _panel(
          padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
                child: Row(
                  children: [
                    _legendDot(scheme.primary, 'Revenue'),
                    const SizedBox(width: 14),
                    _legendDot(sari.accentAmber, 'Profit', dashed: true),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 220,
                width: double.infinity,
                child: _yearTrendChart(
                  revenue: yearRevenue,
                  profit: yearProfit,
                  labels: monthLabels,
                  settings: settings,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        _panel(
          backgroundColor: sari.cardSurface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardTitle('Sales by Category'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: categorySum <= 0
                        ? SizedBox(
                            height: 190,
                            child: Center(
                              child: Text(
                                'No sales yet',
                                style: TextStyle(color: sari.mutedText),
                              ),
                            ),
                          )
                        : SizedBox(
                            height: 190,
                            child: PieChart(
                              PieChartData(
                                startDegreeOffset: -90,
                                sectionsSpace: 2,
                                centerSpaceRadius: 48,
                                centerSpaceColor: sari.cardSurface,
                                sections: [
                                  for (final entry in categoryEntries)
                                    PieChartSectionData(
                                      color: _categoryColors[entry.key],
                                      value: entry.value,
                                      title: '',
                                      radius: 36,
                                    ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final category
                            in DashboardMetrics.salesCategoryOrder)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 14,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: _categoryColors[category],
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      color: scheme.onSurface,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (categoryLookupError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Some older order categories could not be resolved: '
              '$categoryLookupError',
              style: GoogleFonts.outfit(color: sari.danger, fontSize: 12),
            ),
          ),
        const SizedBox(height: 22),

        // Top Products This Month
        Text(
          'Top Products This Month',
          style: GoogleFonts.outfit(
            color: scheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        _panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: top5.isEmpty
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      color: sari.faintText,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No sales yet - complete a checkout to see top products',
                        softWrap: true,
                        style: GoogleFonts.outfit(
                          color: sari.mutedText,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            'Product',
                            style: GoogleFonts.outfit(
                              color: sari.mutedText,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Units',
                            textAlign: TextAlign.right,
                            style: GoogleFonts.outfit(
                              color: sari.mutedText,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Revenue',
                            textAlign: TextAlign.right,
                            style: GoogleFonts.outfit(
                              color: sari.mutedText,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < top5.length; i++) ...[
                      if (i > 0) Divider(height: 14, color: sari.cardBorder),
                      Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: Text(
                              top5[i].key,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              softWrap: true,
                              style: GoogleFonts.outfit(
                                color: scheme.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${top5[i].value}',
                              textAlign: TextAlign.right,
                              style: GoogleFonts.outfit(
                                color: scheme.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              settings.formatMoney(
                                monthSoldRev[top5[i].key] ?? 0,
                              ),
                              textAlign: TextAlign.right,
                              style: GoogleFonts.outfit(
                                color: sari.accentAmber,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 22),

        _panel(
          backgroundColor: sari.cardSurface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardTitle('Payment Method Mix'),
              const SizedBox(height: 8),
              _paymentRow(
                color: _categoryColors['Canned']!,
                label: 'Cash',
                amount: settings.formatMoney(cashTotal),
                caption: '$cashTransactions transactions paid in cash today',
              ),
              Divider(height: 1, color: sari.cardBorder),
              _paymentRow(
                color: _categoryColors['Condiments']!,
                label: 'Credit',
                amount: settings.formatMoney(creditTotal),
                caption: '${creditCustomers.length} credit customers today',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _compactStat({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: sari.cardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sari.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              color: sari.mutedText,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: GoogleFonts.outfit(
                color: scheme.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required String subtitle,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: sari.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: sari.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              color: sari.mutedText,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: GoogleFonts.outfit(
                color: valueColor ?? scheme.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              color: sari.faintText,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// Nice top of Y-axis for ~4 evenly spaced labels.
  double _niceChartMax(double maxVal) {
    if (maxVal <= 0) return 10;
    final padded = maxVal * 1.1;
    final exp = (math.log(padded) / math.ln10).floor();
    final base = math.pow(10, exp).toDouble();
    final fraction = padded / base;
    final double niceFraction;
    if (fraction <= 1) {
      niceFraction = 1;
    } else if (fraction <= 2) {
      niceFraction = 2;
    } else if (fraction <= 5) {
      niceFraction = 5;
    } else {
      niceFraction = 10;
    }
    return niceFraction * base;
  }

  Widget _legendDot(Color color, String label, {bool dashed = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          SizedBox(
            width: 16,
            child: CustomPaint(
              painter: _DashLinePainter(color),
              size: const Size(16, 2),
            ),
          )
        else
          Container(
            width: 16,
            height: 3,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.outfit(
            color: sari.mutedText,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _cardTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.outfit(
        color: scheme.onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _paymentRow({
    required Color color,
    required String label,
    required String amount,
    required String caption,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.outfit(
              color: scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              amount,
              style: GoogleFonts.outfit(
                color: scheme.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              textAlign: TextAlign.right,
              style: GoogleFonts.outfit(
                color: sari.mutedText,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _panel({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
    Color? backgroundColor,
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? sari.cardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sari.cardBorder),
      ),
      child: child,
    );
  }

  Widget _yearTrendChart({
    required List<double> revenue,
    required List<double> profit,
    required List<String> labels,
    required SettingsStore settings,
  }) {
    final maxVal = [
      ...revenue,
      ...profit,
    ].fold<double>(0, (m, v) => v > m ? v : m);
    final chartMax = _niceChartMax(maxVal);
    final interval = chartMax / 4;
    final hasData = maxVal > 0;

    final revenueSpots = List<FlSpot>.generate(
      12,
      (i) => FlSpot(i.toDouble(), revenue[i].clamp(0, double.infinity)),
    );
    final profitSpots = List<FlSpot>.generate(
      12,
      (i) => FlSpot(i.toDouble(), profit[i].clamp(0, double.infinity)),
    );

    return Stack(
      children: [
        LineChart(
          LineChartData(
            minX: 0,
            maxX: 11,
            minY: 0,
            maxY: chartMax,
            clipData: const FlClipData.all(),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: interval,
              getDrawingHorizontalLine: (value) => FlLine(
                color: scheme.onSurface.withValues(alpha: 0.06),
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            lineTouchData: LineTouchData(
              enabled: hasData,
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => sari.cardSurface,
                getTooltipItems: (touched) {
                  return touched.map((spot) {
                    final i = spot.x.toInt();
                    if (i < 0 || i >= labels.length) return null;
                    final isProfit = spot.barIndex == 1;
                    return LineTooltipItem(
                      '${labels[i]} ${isProfit ? 'Profit' : 'Revenue'}\n'
                      '${settings.formatMoney(spot.y)}',
                      GoogleFonts.outfit(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    );
                  }).toList();
                },
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 52,
                  interval: interval,
                  getTitlesWidget: (value, meta) {
                    // Skip edge duplicates / floating-point noise.
                    if (value < -0.001 || value > chartMax + 0.001) {
                      return const SizedBox.shrink();
                    }
                    final nearZero = value.abs() < interval * 0.05;
                    final nearMax = (value - chartMax).abs() < interval * 0.05;
                    if (!nearZero &&
                        !nearMax &&
                        (value / interval - (value / interval).round()).abs() >
                            0.05) {
                      return const SizedBox.shrink();
                    }
                    final compact = settings.formatMoneyCompact(value);
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 6,
                      child: SizedBox(
                        width: 46,
                        child: Text(
                          compact,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: GoogleFonts.outfit(
                            color: sari.faintText,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            height: 1,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 26,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= labels.length || i % 2 != 0) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 6,
                      child: Text(
                        labels[i],
                        style: GoogleFonts.outfit(
                          color: sari.faintText,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: revenueSpots,
                isCurved: true,
                curveSmoothness: 0.28,
                preventCurveOverShooting: true,
                preventCurveOvershootingThreshold: 4.0,
                color: scheme.primary,
                barWidth: 3,
                isStrokeCapRound: true,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  cutOffY: 0,
                  applyCutOffY: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.primary.withValues(alpha: 0.28),
                      scheme.primary.withValues(alpha: 0.02),
                    ],
                  ),
                ),
              ),
              LineChartBarData(
                spots: profitSpots,
                isCurved: true,
                curveSmoothness: 0.28,
                preventCurveOverShooting: true,
                preventCurveOvershootingThreshold: 4.0,
                color: sari.accentAmber,
                barWidth: 2.5,
                isStrokeCapRound: true,
                dashArray: const [6, 4],
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: false),
              ),
            ],
          ),
          duration: const Duration(milliseconds: 450),
        ),
        if (!hasData)
          Center(
            child: Text(
              'No sales yet',
              style: GoogleFonts.outfit(
                color: sari.mutedText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _DashLinePainter extends CustomPainter {
  _DashLinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const dash = 3.0;
    const gap = 2.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
