import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/primary_button.dart';
import '../../l10n/app_localizations.dart';
import '../../services/cart_store.dart';
import '../../services/sales_service.dart';
import '../../services/settings_store.dart';
import '../../widgets/product_image.dart';
import '../credit/credit_screen.dart';
import '../home/main_shell.dart';

/// Receipt-style popup: cart lines + payment + checkout in one view.
class CartCheckoutSheet extends StatefulWidget {
  const CartCheckoutSheet({super.key});

  static Future<void> show(BuildContext context) {
    final sari = context.sari;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: sari.shadow,
      builder: (_) => const CartCheckoutSheet(),
    );
  }

  @override
  State<CartCheckoutSheet> createState() => _CartCheckoutSheetState();
}

class _CartCheckoutSheetState extends State<CartCheckoutSheet> {
  final SalesService _salesService = SalesService();
  final _customerController = TextEditingController();
  String _selectedPaymentMethod = 'Cash';
  String? _errorMessage;
  bool _saving = false;

  @override
  void dispose() {
    _customerController.dispose();
    super.dispose();
  }

  Future<void> _confirmCheckout() async {
    final cart = CartStore.instance;
    if (cart.isEmpty || _saving) return;

    final isCredit = _selectedPaymentMethod == 'Credit / Utang';
    final customerName = isCredit
        ? _customerController.text.trim()
        : _selectedPaymentMethod;

    if (isCredit && customerName.isEmpty) {
      setState(() {
        _errorMessage = context.l10n.text('checkoutCustomerRequired');
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _saving = true;
    });

    final totalAmount = cart.subtotal;

    try {
      for (final item in cart.items) {
        if (item.skipInventory) continue;
        if (item.quantity > item.product.stock) {
          throw StateError(
            context.l10n.text(
              'checkoutInsufficientStock',
              values: {
                'name': item.product.name,
                'need': '${item.quantity}',
                'have': '${item.product.stock}',
              },
            ),
          );
        }
      }

      final itemsMap = cart.items
          .map(
            (item) => {
              'id': item.product.barcode.isNotEmpty
                  ? item.product.barcode
                  : item.product.id,
              'inventoryId': item.product.catalogProductId.isNotEmpty
                  ? item.product.catalogProductId
                  : item.product.id,
              if (item.product.catalogProductId.isNotEmpty)
                'catalogProductId': item.product.catalogProductId,
              'name': item.product.name,
              'category': item.product.category,
              'barcode': item.product.barcode.isNotEmpty
                  ? item.product.barcode
                  : item.product.id,
              'price': item.product.price,
              'quantity': item.quantity,
              if (item.skipInventory) 'skipInventory': true,
            },
          )
          .toList();

      final orderId = await _salesService.recordSale(
        items: itemsMap,
        totalAmount: totalAmount,
        paymentMethod: _selectedPaymentMethod,
        customerName: customerName,
      );

      cart.clear();
      if (!mounted) return;

      Navigator.of(context).pop();

      AppSnackbar.showSuccess(context, context.l10n.text('checkoutThankYou'));

      if (isCredit) {
        final next = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            final dialogScheme = Theme.of(dialogContext).colorScheme;
            final dialogSari = dialogContext.sari;
            return AlertDialog(
              backgroundColor: dialogSari.cardSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: dialogSari.cardBorder),
              ),
              title: Icon(
                Icons.assignment_turned_in_outlined,
                color: dialogSari.accentAmber,
                size: 52,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Utang Recorded!',
                    style: GoogleFonts.outfit(
                      color: dialogScheme.onSurface,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Na-save ang utang ni $customerName '
                    '(${SettingsStore.instance.formatMoney(totalAmount)}).',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      color: dialogSari.mutedText,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              actionsAlignment: MainAxisAlignment.center,
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop('home'),
                  child: Text(
                    'Back to Home',
                    style: GoogleFonts.outfit(
                      color: dialogSari.mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PrimaryButton(
                  label: 'View Credit / Utang',
                  onPressed: () => Navigator.of(dialogContext).pop('credit'),
                ),
              ],
            );
          },
        );
        if (!mounted) return;
        if (next == 'credit') {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const CreditScreen()));
        } else {
          MainShell.requestTab?.call(MainShell.homeTab);
        }
        return;
      }

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final dialogScheme = Theme.of(dialogContext).colorScheme;
          final dialogSari = dialogContext.sari;
          return AlertDialog(
            backgroundColor: dialogSari.cardSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: dialogSari.cardBorder),
            ),
            title: Icon(
              Icons.check_circle_outline_rounded,
              color: dialogScheme.primary,
              size: 52,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Order Confirmed!',
                  style: GoogleFonts.outfit(
                    color: dialogScheme.onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Order $orderId saved. Stock updated.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    color: dialogSari.mutedText,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            actions: [
              PrimaryButton(
                label: context.l10n.text('backToStore'),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ],
          );
        },
      );
    } catch (e, st) {
      debugPrint('[CartCheckoutSheet] error: $e\n$st');
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Bad state: ', '');
      AppSnackbar.showError(
        context,
        context.l10n.text('checkoutFailed', values: {'error': msg}),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _paymentChip(String method, IconData icon) {
    final sari = context.sari;
    final scheme = Theme.of(context).colorScheme;
    final selected = _selectedPaymentMethod == method;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() {
              _selectedPaymentMethod = method;
              _errorMessage = null;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected
                  ? sari.accentAmber.withValues(alpha: 0.16)
                  : sari.fieldFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? sari.accentAmber : sari.cardBorder,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? sari.accentAmber : scheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  method == 'Credit / Utang' ? 'Credit' : method,
                  style: GoogleFonts.outfit(
                    color: scheme.onSurface,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.88;
    final isCredit = _selectedPaymentMethod == 'Credit / Utang';

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 520),
          child: Material(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: ListenableBuilder(
              listenable: Listenable.merge([
                CartStore.instance,
                SettingsStore.instance,
              ]),
              builder: (context, _) {
                final cart = CartStore.instance;
                final items = cart.items;
                return SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: sari.faintText.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.l10n.text('cartTitle'),
                                style: GoogleFonts.outfit(
                                  color: scheme.onSurface,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: Icon(
                                Icons.close_rounded,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: EmptyState(
                              icon: Icons.shopping_cart_outlined,
                              title: context.l10n.text('cartEmpty'),
                              message: context.l10n.text('cartEmptyHint'),
                            ),
                          )
                        else ...[
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: sari.cardSurface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: sari.cardBorder),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          width: 48,
                                          height: 48,
                                          color: sari.imagePlaceholder,
                                          padding: const EdgeInsets.all(3),
                                          child: ProductImage(
                                            imageUrl: item.product.imageUrl,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.product.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.outfit(
                                                color: scheme.onSurface,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              SettingsStore.instance
                                                  .formatMoney(
                                                    item.product.price,
                                                  ),
                                              style: GoogleFonts.outfit(
                                                color: sari.accentAmber,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            cart.decrement(item.product.id),
                                        icon: Icon(
                                          Icons.remove_circle_outline_rounded,
                                          color: sari.mutedText,
                                          size: 20,
                                        ),
                                      ),
                                      Text(
                                        '${item.quantity}',
                                        style: GoogleFonts.outfit(
                                          color: scheme.onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            cart.increment(item.product.id),
                                        icon: Icon(
                                          Icons.add_circle_outline_rounded,
                                          color: scheme.primary,
                                          size: 20,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            cart.remove(item.product.id),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          color: sari.danger,
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                context.l10n.text(
                                  cart.itemCount == 1
                                      ? 'itemCount'
                                      : 'itemCountPlural',
                                  values: {'count': '${cart.itemCount}'},
                                ),
                                style: GoogleFonts.outfit(
                                  color: sari.mutedText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                SettingsStore.instance.formatMoney(
                                  cart.subtotal,
                                ),
                                style: GoogleFonts.outfit(
                                  color: scheme.onSurface,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _paymentChip('Cash', Icons.payments_outlined),
                              const SizedBox(width: 10),
                              _paymentChip(
                                'Credit / Utang',
                                Icons.assignment_outlined,
                              ),
                            ],
                          ),
                          if (isCredit) ...[
                            const SizedBox(height: 12),
                            AppTextField(
                              controller: _customerController,
                              hintText: context.l10n.text('borrowerNameHint'),
                              prefixIcon: Icons.person_outline_rounded,
                              onChanged: (_) {
                                if (_errorMessage != null) {
                                  setState(() => _errorMessage = null);
                                }
                              },
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  _errorMessage!,
                                  style: GoogleFonts.outfit(
                                    color: sari.danger,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                          const SizedBox(height: 14),
                          PrimaryButton(
                            label: context.l10n.text('checkout'),
                            isLoading: _saving,
                            onPressed: _confirmCheckout,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
