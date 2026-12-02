import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/product_categories.dart';
import '../../l10n/app_localizations.dart';
import '../../models/product.dart';
import '../../screens/scan/barcode_scan_page.dart';
import '../../services/settings_store.dart';
import '../../widgets/product_image.dart';
import '../theme/app_theme.dart';
import 'dialog_action_buttons.dart';

class ProductEditDialog extends StatefulWidget {
  const ProductEditDialog({
    super.key,
    required this.product,
    required this.onSave,
  });

  final Product product;
  final Future<void> Function(Product updated) onSave;

  static Future<void> show(
    BuildContext context, {
    required Product product,
    required Future<void> Function(Product updated) onSave,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ProductEditDialog(product: product, onSave: onSave),
    );
  }

  @override
  State<ProductEditDialog> createState() => _ProductEditDialogState();
}

class _ProductEditDialogState extends State<ProductEditDialog> {
  final ImagePicker _imagePicker = ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _stockController;
  late final TextEditingController _barcodeController;
  late String _category;
  late String _imageUrl;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product.name);
    _priceController = TextEditingController(
      text: product.price.toStringAsFixed(2),
    );
    _stockController = TextEditingController(text: product.stock.toString());
    _barcodeController = TextEditingController(text: product.barcode);
    _imageUrl = product.imageUrl;
    final categories = ProductCategories.forPicker;
    _category = categories.contains(product.category)
        ? product.category
        : (product.category.trim().isEmpty
              ? categories.first
              : product.category);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final barcode = await BarcodeScanPage.scan(context);
    if (!mounted || barcode == null || barcode.isEmpty) return;
    setState(() {
      _barcodeController.text = barcode;
      _errorMessage = null;
    });
  }

  Future<void> _pickImage() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        imageQuality: 60,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 500 * 1024) {
        if (!mounted) return;
        setState(() => _errorMessage = context.l10n.text('photoTooLarge'));
        return;
      }
      if (!mounted) return;
      setState(() {
        _imageUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        _errorMessage = null;
      });
    } catch (error, stackTrace) {
      debugPrint(
        '[ProductEditDialog] Image selection failed: $error\n$stackTrace',
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.text(
          'failed',
          values: {'error': '$error'},
        );
      });
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final price = double.tryParse(_priceController.text.trim());
    final stock = int.tryParse(_stockController.text.trim());
    if (name.isEmpty) {
      setState(() => _errorMessage = context.l10n.text('productNameRequired'));
      return;
    }
    if (price == null || price < 0) {
      setState(() => _errorMessage = context.l10n.text('invalidPrice'));
      return;
    }
    if (stock == null || stock < 0) {
      setState(() => _errorMessage = context.l10n.text('quantityMinimum'));
      return;
    }

    final updated = widget.product.copyWith(
      name: name,
      category: _category,
      price: price,
      stock: stock,
      barcode: _barcodeController.text.trim(),
      imageUrl: _imageUrl,
    );

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await widget.onSave(updated);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error, stackTrace) {
      debugPrint('[ProductEditDialog] Save failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.text(
          'failed',
          values: {'error': '$error'},
        );
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    final theme = Theme.of(context);
    final sari = context.sari;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: sari.cardBorder),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.outfit(color: sari.mutedText, fontSize: 13),
      prefixIcon: Icon(icon, color: sari.mutedText, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: sari.fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.3),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller,
    IconData icon, {
    TextInputType? keyboardType,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      enabled: !_saving,
      style: GoogleFonts.outfit(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: 14,
      ),
      decoration: _decoration(label, icon, suffix: suffix),
      onChanged: (_) {
        if (_errorMessage != null) setState(() => _errorMessage = null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final availableHeight = media.size.height - media.viewInsets.bottom - 48;
    final maxHeight = availableHeight
        .clamp(0, media.size.height * 0.85)
        .toDouble();
    final categories = [
      ...ProductCategories.forPicker,
      if (_category.isNotEmpty &&
          !ProductCategories.forPicker.contains(_category))
        _category,
    ];

    return Dialog(
      alignment: Alignment.center,
      backgroundColor: sari.cardSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.text('productEditTitle'),
                      style: GoogleFonts.outfit(
                        color: scheme.onSurface,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    tooltip: context.l10n.text('cancel'),
                    icon: Icon(Icons.close_rounded, color: sari.mutedText),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: context.l10n.text('productPhoto'),
                  child: InkWell(
                    onTap: _saving ? null : _pickImage,
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 60,
                            height: 60,
                            child: ProductImage(
                              imageUrl: _imageUrl,
                              fit: BoxFit.cover,
                              placeholderIcon: Icons.add_a_photo_outlined,
                            ),
                          ),
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: sari.accentAmber,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: sari.cardSurface,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.camera_alt_rounded,
                              color: sari.onAccentAmber,
                              size: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _field(
                context.l10n.text('itemName'),
                _nameController,
                Icons.inventory_2_outlined,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: _decoration(
                  context.l10n.text('category'),
                  Icons.category_outlined,
                ),
                dropdownColor: sari.cardSurface,
                style: GoogleFonts.outfit(
                  color: scheme.onSurface,
                  fontSize: 14,
                ),
                items: [
                  for (final category in categories)
                    DropdownMenuItem(
                      value: category,
                      child: Text(context.l10n.category(category)),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _category = value;
                            _errorMessage = null;
                          });
                        }
                      },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      context.l10n.text(
                        'priceLabel',
                        values: {
                          'symbol': SettingsStore.instance.currencySymbol,
                        },
                      ),
                      _priceController,
                      Icons.payments_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _field(
                      context.l10n.text('stock'),
                      _stockController,
                      Icons.layers_outlined,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _field(
                context.l10n.text('barcode'),
                _barcodeController,
                Icons.qr_code_2_rounded,
                suffix: IconButton(
                  tooltip: context.l10n.text('navScan'),
                  onPressed: _saving ? null : _scanBarcode,
                  icon: Icon(
                    Icons.qr_code_scanner_rounded,
                    color: sari.mutedText,
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: GoogleFonts.outfit(color: sari.danger, fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              DialogActionButtons(
                cancelLabel: context.l10n.text('cancel'),
                confirmLabel: context.l10n.text('save'),
                busy: _saving,
                onCancel: () => Navigator.pop(context),
                onConfirm: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
