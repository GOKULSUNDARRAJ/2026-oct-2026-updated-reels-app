part of 'deal_creation_bottom_sheet.dart';

extension _DealCreationBottomSheetUiPart on _DealCreationBottomSheetState {
  // Dynamic Offer-Type Form Builder
  Widget _buildDynamicDealFields() {
    switch (_selectedOfferType) {
      // A. FLAT OFF ( and Flat off (Uber One) )
      case 'Flat off':
      case 'Flat off (Uber One)':
        final bool isUberOne = _selectedOfferType == 'Flat off (Uber One)';
        final bool hasInvalidOfferPrice = _origPrice > 0 &&
            _directOfferPrice > 0 &&
            _directOfferPrice >= _origPrice;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel(
              isUberOne ? 'Uber One Eligible Menu Item' : 'Menu Item Name',
            ),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _menuItemController,
              hintText:
                  'Enter menu item name (e.g., Chicken Tikka Masala)',
              highlightBorder: true,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Original Price'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '20.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel(
                        isUberOne ? 'Member Offer Price' : 'Offer Price',
                      ),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _offerPriceController,
                        prefixSymbol: '₹',
                        hintText: '17.00',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hasInvalidOfferPrice) ...[
              const SizedBox(height: 6),
              Text(
                'Offer price must be greater than ₹0 and less than the original price (${_DealCreationBottomSheetState._formatCurrency(_origPrice)}).',
                style: const TextStyle(
                  color: _DealCreationBottomSheetState._errorRed,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (isUberOne) ...[
              const SizedBox(height: 12),
              _buildLabel('Minimum Member Order Value', isRequired: false),
              const SizedBox(height: 6),
              _buildPrefixNumberField(
                controller: _minOrderValueController,
                prefixSymbol: '₹',
                hintText: '149.00',
              ),
            ],
            const SizedBox(height: 12),
            _buildCalculatedSummaryBox(
              title: 'Automatically Calculated Savings & Discount',
              primaryValue:
                  'Savings: ${_DealCreationBottomSheetState._formatCurrency(_calculatedSavings)}',
              secondaryBadge:
                  '${_DealCreationBottomSheetState._formatPercent(_calculatedDiscountPercent)} OFF',
            ),
          ],
        );

      // B. FREE ITEM
      case 'Free Item':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 13,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Purchase Item Name'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _menuItemController,
                        hintText: 'e.g., Chicken Burger',
                        highlightBorder: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 9,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Purchase Item Price'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '150.00',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildLabel('Free Item Name (Select or Enter)'),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _freeItemNameController,
              hintText: 'Enter or select free item (e.g., Garlic Naan)',
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children:
                    _DealCreationBottomSheetState._presetFreeItems.map((preset) {
                  final bool selected =
                      _freeItemNameController.text.trim().toLowerCase() ==
                          preset.toLowerCase();
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        setState(() {
                          _freeItemNameController.text = preset;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? _DealCreationBottomSheetState._darkGreen
                              : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected
                                ? _DealCreationBottomSheetState._darkGreen
                                : _DealCreationBottomSheetState._fieldBorder,
                          ),
                        ),
                        child: Text(
                          '+ $preset',
                          style: TextStyle(
                            color: selected
                                ? Colors.white
                                : const Color(0xFF1E293B),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Free Item Quantity',
                    controller: _freeItemQtyController,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Minimum Purchase Qty',
                    controller: _minPurchaseQtyController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildCalculatedSummaryBox(
              title: 'Free Item Offer Summary',
              primaryValue:
                  'Buy $_minPurchaseQty × ${_menuItemController.text.trim().isNotEmpty ? _menuItemController.text.trim() : 'Item'}',
              secondaryBadge:
                  'Get $_freeItemQty × ${_freeItemNameController.text.trim().isNotEmpty ? _freeItemNameController.text.trim() : 'Free Item'} FREE',
            ),
          ],
        );

      // C. BUY 1 GET 1 FREE
      case 'Buy 1 Get 1 Free':
        final int buyQ = _bogoBuyQty;
        final int freeQ = _bogoFreeQty;
        final int totalQ = buyQ + freeQ;
        final double regPrice = _origPrice > 0 ? _origPrice : 20.0;
        final double totalPayable = regPrice * buyQ;
        final double effectivePerItem =
            totalQ > 0 ? totalPayable / totalQ : regPrice;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 13,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Menu Item Name'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _menuItemController,
                        hintText: 'e.g., Chicken Burger',
                        highlightBorder: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 9,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Regular Price / Item'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '20.00',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Required Purchase Qty',
                    controller: _bogoBuyQtyController,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Free Quantity',
                    controller: _bogoFreeQtyController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildQuantityStepperField(
              label: 'Maximum Redemptions per Customer',
              controller: _maxRedemptionsController,
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _DealCreationBottomSheetState._lightMintCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _DealCreationBottomSheetState._mintBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Offer Summary: Buy $buyQ, Get $freeQ Free',
                          style: const TextStyle(
                            color: _DealCreationBottomSheetState._darkGreen,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _DealCreationBottomSheetState._darkGreen,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${_DealCreationBottomSheetState._formatCurrency(effectivePerItem)} / item',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Customer pays ${_DealCreationBottomSheetState._formatCurrency(totalPayable)} for $buyQ ${buyQ == 1 ? 'item' : 'items'} and receives $totalQ items (effective ${_DealCreationBottomSheetState._formatCurrency(effectivePerItem)} per item).',
                    style: const TextStyle(
                      color: Color(0xFF156943),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

      // D. PERCENT OFF ( and Percent off with Periodic Budget )
      case 'Percent off':
      case 'Percent off with Periodic Budget':
        final bool hasBudget =
            _selectedOfferType == 'Percent off with Periodic Budget';
        final bool invalidPct =
            _discountPercentController.text.trim().isNotEmpty &&
                (_discountPct < 1 || _discountPct > 100);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Menu Item Name'),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _menuItemController,
              hintText:
                  'Enter menu item name (e.g., Chicken Tikka Masala)',
              highlightBorder: true,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Original Price'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '200.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Discount Percentage'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _discountPercentController,
                        prefixSymbol: '%',
                        hintText: '15',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (invalidPct) ...[
              const SizedBox(height: 6),
              const Text(
                'Discount percentage must be between 1% and 100%.',
                style: TextStyle(
                  color: _DealCreationBottomSheetState._errorRed,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (hasBudget) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLabel('Periodic Budget Cap'),
                        const SizedBox(height: 6),
                        _buildPrefixNumberField(
                          controller: _periodicBudgetController,
                          prefixSymbol: '₹',
                          hintText: '5000.00',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLabel('Budget Period'),
                        const SizedBox(height: 6),
                        Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _DealCreationBottomSheetState._fieldBorder,
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _periodicBudgetPeriod,
                              isExpanded: true,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              items: const ['Daily', 'Weekly', 'Monthly']
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(p),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() {
                                    _periodicBudgetPeriod = v;
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            _buildCalculatedSummaryBox(
              title: 'Automatically Calculated Offer Price & Savings',
              primaryValue:
                  'Offer Price: ${_DealCreationBottomSheetState._formatCurrency(_calculatedOfferPrice)}',
              secondaryBadge:
                  'Save ${_DealCreationBottomSheetState._formatCurrency(_calculatedSavings)}',
            ),
          ],
        );

      // E. MENU ITEM DISCOUNT
      case 'Menu Item Discount':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Select Menu Item'),
            const SizedBox(height: 6),
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF4C8C74), width: 1.2),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCatalogMenuItem,
                  hint: const Text(
                    'Choose an existing menu item to auto-fill price',
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                  ),
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _DealCreationBottomSheetState._darkGreen,
                  ),
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  items: _existingMenuCatalog.map((item) {
                    return DropdownMenuItem<String>(
                      value: item.name,
                      child: Text(
                        '${item.name} · ${_DealCreationBottomSheetState._formatCurrency(item.price)} (${item.category})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (selectedName) {
                    if (selectedName != null) {
                      final match = _existingMenuCatalog.firstWhere(
                        (e) => e.name == selectedName,
                      );
                      setState(() {
                        _selectedCatalogMenuItem = match.name;
                        _menuItemController.text = match.name;
                        _originalPriceController.text =
                            match.price.toStringAsFixed(2);
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildLabel('Menu Item Name'),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _menuItemController,
              hintText: 'Or enter custom menu item name',
            ),
            const SizedBox(height: 12),
            _buildDiscountTypeToggle(),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Original Price'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '220.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel(
                        _discountMode == 'Fixed Amount'
                            ? 'Discount Value (₹)'
                            : 'Discount Value (%)',
                      ),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _discountMode == 'Fixed Amount'
                            ? _discountFixedController
                            : _discountPercentController,
                        prefixSymbol:
                            _discountMode == 'Fixed Amount' ? '₹' : '%',
                        hintText:
                            _discountMode == 'Fixed Amount' ? '30.00' : '15',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildCalculatedSummaryBox(
              title: 'Final Offer Price & Savings Summary',
              primaryValue:
                  'Final Offer: ${_DealCreationBottomSheetState._formatCurrency(_calculatedOfferPrice)}',
              secondaryBadge:
                  'Save ${_DealCreationBottomSheetState._formatCurrency(_calculatedSavings)} (${_DealCreationBottomSheetState._formatPercent(_calculatedDiscountPercent)} OFF)',
            ),
          ],
        );

      // F. FREE DELIVERY
      case 'Free Delivery':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Offer Title'),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _freeDeliveryTitleController,
              hintText: 'e.g., Free Delivery on All Weekend Orders',
              highlightBorder: true,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Minimum Order Value', isRequired: false),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _minOrderValueController,
                        prefixSymbol: '₹',
                        hintText: '199.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Max Delivery Cap', isRequired: false),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _maxDeliveryCapController,
                        prefixSymbol: '₹',
                        hintText: '50.00',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildLabel('Applicable Delivery Methods'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children:
                  _DealCreationBottomSheetState._allDeliveryMethods.map((method) {
                final bool isSelected =
                    _selectedDeliveryMethods.contains(method);
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    setState(() {
                      if (isSelected && _selectedDeliveryMethods.length > 1) {
                        _selectedDeliveryMethods.remove(method);
                      } else {
                        _selectedDeliveryMethods.add(method);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _DealCreationBottomSheetState._darkGreen
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? _DealCreationBottomSheetState._darkGreen
                            : _DealCreationBottomSheetState._fieldBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSelected
                              ? Icons.check_circle
                              : Icons.local_shipping_outlined,
                          size: 14,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          method,
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF1E293B),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        );

      // G. HAPPY HOUR PROMOTION
      case 'Happy Hour Promotion':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Menu Item or Applicable Menu Items'),
            const SizedBox(height: 6),
            _buildTextField(
              controller: _menuItemController,
              hintText: 'e.g., Starters, Mocktails & Tandoori Platter',
              highlightBorder: true,
            ),
            const SizedBox(height: 12),
            _buildDiscountTypeToggle(),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Original Price'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '180.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel(
                        _discountMode == 'Fixed Amount'
                            ? 'Discount Value (₹)'
                            : 'Discount Value (%)',
                      ),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _discountMode == 'Fixed Amount'
                            ? _discountFixedController
                            : _discountPercentController,
                        prefixSymbol:
                            _discountMode == 'Fixed Amount' ? '₹' : '%',
                        hintText:
                            _discountMode == 'Fixed Amount' ? '40.00' : '20',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildCalculatedSummaryBox(
              title: 'Happy Hour Final Offer Price',
              primaryValue:
                  'Final Offer: ${_DealCreationBottomSheetState._formatCurrency(_calculatedOfferPrice)}',
              secondaryBadge:
                  'Save ${_DealCreationBottomSheetState._formatCurrency(_calculatedSavings)} (${_DealCreationBottomSheetState._formatPercent(_calculatedDiscountPercent)} OFF)',
            ),
            const SizedBox(height: 12),
            _buildHappyHourScheduleSection(sectionLabel: 'Happy Hour'),
          ],
        );

      // H. BOGO (Custom Schedule)
      case 'BOGO (Custom Schedule)':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Buy Item Name'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _menuItemController,
                        hintText: 'e.g., 12-inch Pizza',
                        highlightBorder: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Get Free Item Name'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _freeItemNameController,
                        hintText: 'e.g., 12-inch Pizza',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLabel('Regular Price / Item'),
                      const SizedBox(height: 6),
                      _buildPrefixNumberField(
                        controller: _originalPriceController,
                        prefixSymbol: '₹',
                        hintText: '299.00',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Buy Qty',
                    controller: _bogoBuyQtyController,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildQuantityStepperField(
                    label: 'Free Qty',
                    controller: _bogoFreeQtyController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildHappyHourScheduleSection(sectionLabel: 'Schedule'),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildAvailableThroughCard({
    required String label,
    required IconData icon,
  }) {
    final bool isSelected = _availableChannel == label;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          setState(() {
            _availableChannel = label;
          });
        },
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFEAF6F0) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2E855A)
                  : _DealCreationBottomSheetState._fieldBorder,
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected
                    ? _DealCreationBottomSheetState._darkGreen
                    : const Color(0xFF1E293B),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (isSelected)
                const Icon(
                  Icons.check_circle,
                  color: _DealCreationBottomSheetState._darkGreen,
                  size: 16,
                )
              else
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFCBD5E1),
                      width: 1.3,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDealCreationModalBody(BuildContext context) {
    final preview = _buildPreviewContent();
    final String? inlineValidationError =
        _showValidationErrors ? _validateCurrentOffer() : null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
        left: 16,
        right: 16,
        top: 14,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Drag Handle Indicator
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Step 1: Offer type
              _buildStepHeader(
                stepNumber: '1',
                title: 'Offer type',
              ),
              const SizedBox(height: 12),

              // Row 1 of Offer types
              Row(
                children: [
                  _buildOfferTypeChip(
                    label: 'Flat off',
                    icon: Icons.local_offer,
                    flex: 24,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Free Item',
                    icon: Icons.card_giftcard,
                    flex: 25,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Buy 1 Get 1 Free',
                    icon: Icons.shopping_cart,
                    flex: 34,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Percent off',
                    icon: Icons.percent,
                    flex: 26,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Row 2 of Offer types
              Row(
                children: [
                  _buildOfferTypeChip(
                    label: 'Menu Item Discount',
                    icon: Icons.restaurant,
                    flex: 34,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Free Delivery',
                    icon: Icons.local_shipping,
                    flex: 26,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Percent off with Periodic Budget',
                    icon: Icons.calendar_today_outlined,
                    flex: 46,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Row 3 of Offer types
              Row(
                children: [
                  _buildOfferTypeChip(
                    label: 'Happy Hour Promotion',
                    icon: Icons.access_time,
                    flex: 36,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'Flat off (Uber One)',
                    icon: Icons.workspace_premium,
                    flex: 31,
                  ),
                  const SizedBox(width: 6),
                  _buildOfferTypeChip(
                    label: 'BOGO (Custom Schedule)',
                    icon: Icons.sync,
                    flex: 37,
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Live Customer Preview Section
              const Text(
                'Live customer preview',
                style: TextStyle(
                  color: Color(0xFF667766),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),

              Container(
                key: const ValueKey('live_customer_preview_card'),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey[200]!),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Dark Warm Gradient Header Card
                    Container(
                      padding: const EdgeInsets.only(
                        top: 20,
                        left: 18,
                        right: 18,
                        bottom: 18,
                      ),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF5A0A18),
                            Color(0xFF2C040C),
                          ],
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -20,
                            top: -15,
                            child: Container(
                              width: 130,
                              height: 130,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    const Color(0xFFF1AE3E).withOpacity(0.35),
                                border: Border.all(
                                  color:
                                      const Color(0xFFC41634).withOpacity(0.4),
                                  width: 14,
                                ),
                              ),
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFAD055),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      preview['badge']!,
                                      style: const TextStyle(
                                        color: Color(0xFF33060E),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  if ((preview['savingsBadge'] ?? '')
                                      .isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        preview['savingsBadge']!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                preview['title']!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  height: 1.15,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                preview['priceLine']!,
                                style: const TextStyle(
                                  color: Color(0xFFF5C6CE),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if ((preview['extraInfoLine'] ?? '')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  preview['extraInfoLine']!,
                                  style: const TextStyle(
                                    color: Color(0xFFFDE68A),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Preview Card Body
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFFFFF5F7),
                                  border: Border.all(color: Colors.grey[200]!),
                                  image: widget.shopPhotoUrl.startsWith('http')
                                      ? DecorationImage(
                                          image: NetworkImage(
                                            widget.shopPhotoUrl,
                                          ),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: widget.shopPhotoUrl.startsWith('http')
                                    ? null
                                    : const Center(
                                        child: Icon(
                                          Icons.soup_kitchen_outlined,
                                          color: Color(0xFFB8122E),
                                          size: 20,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.shopName,
                                      style: const TextStyle(
                                        color: Color(0xFF1F291F),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '1.2 miles away · $_availableChannel',
                                      style: const TextStyle(
                                        color: Color(0xFF7A8A7A),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            preview['description']!,
                            style: const TextStyle(
                              color: Color(0xFF3A4A3A),
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF0F2),
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFFFB3C0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.storefront_rounded,
                                  color: Color(0xFFEF0028),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    (_selectedOfferType == 'Buy 1 Get 1 Free'
                                                ? _maxRedemptions
                                                : _selectedSwipeLimit) <=
                                            1
                                        ? 'Swipe only in front of the shop to claim (1-time swipe only)'
                                        : 'Swipe only in front of the shop to claim (Can swipe ${_selectedOfferType == 'Buy 1 Get 1 Free' ? _maxRedemptions : _selectedSwipeLimit} times)',
                                    style: const TextStyle(
                                      color: Color(0xFF99001A),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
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
              ),

              const SizedBox(height: 20),

              // Step 2: Deal details
              _buildStepHeader(
                stepNumber: '2',
                title: 'Deal details · $_selectedOfferType',
              ),
              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _DealCreationBottomSheetState._mintBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Offer-type specific dynamic fields
                    _buildDynamicDealFields(),

                    const SizedBox(height: 14),

                    // Shared Field: Available Through (2x2 clean grid so text is never clipped)
                    _buildLabel('Available Through'),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _buildAvailableThroughCard(
                          label: 'In Restaurant Only',
                          icon: Icons.restaurant,
                        ),
                        const SizedBox(width: 8),
                        _buildAvailableThroughCard(
                          label: 'Takeaway',
                          icon: Icons.shopping_bag_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildAvailableThroughCard(
                          label: 'Delivery',
                          icon: Icons.moped,
                        ),
                        const SizedBox(width: 8),
                        _buildAvailableThroughCard(
                          label: 'Collection',
                          icon: Icons.storefront_outlined,
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Shared Fields: Expiry Date * & Expiry Time *
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('Expiry Date'),
                              const SizedBox(height: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _selectedExpiryDate.isBefore(
                                      DateTime.now().subtract(
                                        const Duration(days: 1),
                                      ),
                                    )
                                        ? DateTime.now()
                                        : _selectedExpiryDate,
                                    firstDate: DateTime.now(),
                                    lastDate: DateTime.now()
                                        .add(const Duration(days: 365)),
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      _selectedExpiryDate = picked;
                                      _hasPickedExpiryDate = true;
                                    });
                                  }
                                },
                                child: Container(
                                  height: 42,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _DealCreationBottomSheetState
                                          ._fieldBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_outlined,
                                        color: Color(0xFF475569),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${_selectedExpiryDate.day.toString().padLeft(2, '0')}/${_selectedExpiryDate.month.toString().padLeft(2, '0')}/${_selectedExpiryDate.year}',
                                          style: TextStyle(
                                            color: _hasPickedExpiryDate
                                                ? const Color(0xFF0F172A)
                                                : const Color(0xFF475569),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('Expiry Time'),
                              const SizedBox(height: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  final pickedTime = await showTimePicker(
                                    context: context,
                                    initialTime: _selectedExpiryTime,
                                  );
                                  if (pickedTime != null) {
                                    setState(() {
                                      _selectedExpiryTime = pickedTime;
                                      _hasPickedExpiryTime = true;
                                    });
                                  }
                                },
                                child: Container(
                                  height: 42,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _DealCreationBottomSheetState
                                          ._fieldBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.access_time,
                                        color: Color(0xFF475569),
                                        size: 17,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${_selectedExpiryTime.hour.toString().padLeft(2, '0')}:${_selectedExpiryTime.minute.toString().padLeft(2, '0')}',
                                          style: TextStyle(
                                            color: _hasPickedExpiryTime
                                                ? const Color(0xFF0F172A)
                                                : const Color(0xFF475569),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.keyboard_arrow_down,
                                        color: Color(0xFF475569),
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    if (inlineValidationError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: _DealCreationBottomSheetState._errorRed,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                inlineValidationError,
                                style: const TextStyle(
                                  color:
                                      _DealCreationBottomSheetState._errorRed,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Step 3: Deal Swipe Count
              _buildStepHeader(
                stepNumber: '3',
                title: 'Deal Swipe Count',
                subtitle:
                    'How many times can each user swipe to claim this deal?',
                showInfoIcon: true,
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  for (int i = 0; i < const [1, 2, 3, 5, 10].length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final int countVal = const [1, 2, 3, 5, 10][i];
                          final bool isSelected =
                              _selectedSwipeLimit == countVal;
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(() {
                                _selectedSwipeLimit = countVal;
                                _swipeLimitController.text =
                                    countVal.toString();
                                _maxRedemptionsController.text =
                                    countVal.toString();
                              });
                            },
                            child: Container(
                              height: 36,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _DealCreationBottomSheetState._darkGreen
                                    : const Color(0xFFEEF3F0),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                countVal == 1 ? '1 Time' : '$countVal Times',
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF1E293B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  const Text(
                    'Custom swipe count:',
                    style: TextStyle(
                      color: Color(0xFF1E293B),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _DealCreationBottomSheetState._fieldBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () {
                            if (_selectedSwipeLimit > 1) {
                              setState(() {
                                _selectedSwipeLimit--;
                                _swipeLimitController.text =
                                    _selectedSwipeLimit.toString();
                                _maxRedemptionsController.text =
                                    _selectedSwipeLimit.toString();
                              });
                            }
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE6ECE9),
                              borderRadius: BorderRadius.horizontal(
                                left: Radius.circular(5),
                              ),
                            ),
                            child: const Icon(
                              Icons.remove,
                              size: 16,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 52,
                          height: 32,
                          child: TextField(
                            controller: _swipeLimitController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding:
                                  EdgeInsets.symmetric(vertical: 7),
                            ),
                            onChanged: (val) {
                              final parsed = int.tryParse(val.trim());
                              if (parsed != null && parsed >= 1) {
                                setState(() {
                                  _selectedSwipeLimit = parsed;
                                  _maxRedemptionsController.text =
                                      parsed.toString();
                                });
                              }
                            },
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _selectedSwipeLimit++;
                              _swipeLimitController.text =
                                  _selectedSwipeLimit.toString();
                              _maxRedemptionsController.text =
                                  _selectedSwipeLimit.toString();
                            });
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE6ECE9),
                              borderRadius: BorderRadius.horizontal(
                                right: Radius.circular(5),
                              ),
                            ),
                            child: const Icon(
                              Icons.add,
                              size: 16,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // Action Buttons Row (Cancel & Save deal)
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: TextButton(
                        onPressed: widget.onCancel,
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFFEAF0ED),
                          foregroundColor: const Color(0xFF1E293B),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _handleSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              _DealCreationBottomSheetState._darkGreen,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Save deal',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
