import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/place_selection.dart';
import '../models/request_model.dart';
import '../providers/pricing_provider.dart';
import '../providers/form_provider.dart';
import '../providers/request_provider.dart';
import '../screens/confirmation_screen.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../utils/geo.dart';
import 'budget_slider.dart';
import 'coming_soon_dialog.dart';
import 'place_field.dart';
import 'price_card.dart';

/// Shared form behind the Send, Receive and Shopper screens.
class ErrandForm extends ConsumerStatefulWidget {
  const ErrandForm({super.key, required this.service});

  final ServiceType service;

  @override
  ConsumerState<ErrandForm> createState() => _ErrandFormState();
}

class _ErrandFormState extends ConsumerState<ErrandForm> {
  final _formKey = GlobalKey<FormState>();
  bool _submitting = false;
  late final TextEditingController _pickup;
  late final TextEditingController _delivery;
  late final TextEditingController _description;
  late final TextEditingController _instructions;
  late final TextEditingController _store;

  ServiceType get _service => widget.service;
  bool get _isShopper => _service == ServiceType.shopper;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(formProvider(_service));
    _pickup = TextEditingController(text: draft.pickup);
    _delivery = TextEditingController(text: draft.delivery);
    _description = TextEditingController(text: draft.description);
    _instructions = TextEditingController(text: draft.instructions);
    _store = TextEditingController(text: draft.storeName);
  }

  @override
  void dispose() {
    _pickup.dispose();
    _delivery.dispose();
    _description.dispose();
    _instructions.dispose();
    _store.dispose();
    super.dispose();
  }

  FormNotifier get _notifier => ref.read(formProvider(_service).notifier);

  String? _required(String? v, String what) =>
      (v == null || v.trim().isEmpty) ? 'Please enter $what' : null;

  /// Delivery can't be where the pickup is. Compares the picked places when
  /// both have one, otherwise the typed text.
  String? _sameAsPickup(String text, PlaceSelection? place) {
    if (_isShopper) return null;
    final pickupPlace = ref.read(formProvider(_service)).pickupPlace;
    final same = (place != null && pickupPlace != null)
        ? place.placeId == pickupPlace.placeId
        : text.trim().toLowerCase() == _pickup.text.trim().toLowerCase();
    return same ? "Pickup and delivery can't be the same place" : null;
  }

  /// The two picked places, once there are two.
  static (GeoPoint, GeoPoint)? _trip(FormDraft draft) {
    final from = draft.pickupPlace, to = draft.deliveryPlace;
    if (from == null || to == null) return null;
    return (GeoPoint(from.lat, from.lng), GeoPoint(to.lat, to.lng));
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    if (!_service.available) {
      await showComingSoon(
        context,
        title: 'Shopper is coming soon',
        message:
            "We're finishing photo approval and secure payment so you can "
            "trust every purchase. We'll let you know when it's ready.",
      );
      return;
    }

    final draft = ref.read(formProvider(_service));
    final trip = _trip(draft);
    final quote = trip == null ? null : ref.read(quoteProvider(trip)).value;
    if (quote == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('We need a price before you can pay.')),
      );
      return;
    }
    final request = draft.toRequest(_service, quote: quote);

    setState(() => _submitting = true);
    try {
      final placed = await ref.read(requestActionsProvider).submit(request);
      if (!mounted) return;
      // The confirmation screen starts the payment as soon as it opens.
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ConfirmationScreen(
            request: placed.request,
            order: placed.order,
            payOnOpen: true,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      // The price may have expired: fetch a fresh one.
      ref.invalidate(quoteProvider(trip!));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("We couldn't send your request. Please try again."),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(formProvider(_service));
    final trip = _isShopper ? null : _trip(draft);
    final quote = trip == null ? null : ref.watch(quoteProvider(trip));

    return Form(
      key: _formKey,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (_isShopper) ...[
            TextFormField(
              controller: _store,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: _notifier.setStoreName,
              validator: (v) => _required(v, 'a store name'),
              decoration: const InputDecoration(
                labelText: 'Store name',
                hintText: 'e.g. Superbalist, Woolworths',
                prefixIcon: Icon(
                  Icons.storefront_outlined,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              minLines: 3,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _notifier.setDescription,
              validator: (v) => (v == null || v.trim().length < 5)
                  ? 'Describe what to buy (size, colour, brand...)'
                  : null,
              decoration: const InputDecoration(
                labelText: 'What to buy',
                hintText: 'e.g. Levi\'s jeans, black, size 32',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            PlaceField(
              controller: _delivery,
              label: 'Delivery address',
              icon: Icons.location_on,
              emptyMessage: 'Please enter a delivery address',
              onTextChanged: _notifier.setDelivery,
              onPlaceChanged: _notifier.setDeliveryPlace,
            ),
            const SizedBox(height: 14),
            BudgetSlider(
              label: 'Max budget',
              value: draft.budget,
              onChanged: _notifier.setBudget,
            ),
          ] else ...[
            PlaceField(
              controller: _pickup,
              label: _service == ServiceType.receive
                  ? 'Where to pick up'
                  : 'Pickup address',
              icon: Icons.trip_origin,
              emptyMessage: 'Please enter a pickup address',
              requirePlace: true,
              onTextChanged: _notifier.setPickup,
              onPlaceChanged: _notifier.setPickupPlace,
            ),
            const SizedBox(height: 14),
            PlaceField(
              controller: _delivery,
              label: 'Delivery address',
              icon: Icons.location_on,
              emptyMessage: 'Please enter a delivery address',
              extraValidator: _sameAsPickup,
              requirePlace: true,
              onTextChanged: _notifier.setDelivery,
              onPlaceChanged: _notifier.setDeliveryPlace,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onChanged: _notifier.setDescription,
              validator: (v) => (v == null || v.trim().length < 3)
                  ? 'What are we moving? (e.g. Groceries)'
                  : null,
              decoration: const InputDecoration(
                labelText: 'Item description',
                prefixIcon: Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final item in AppConstants.itemDescriptions)
                  ActionChip(
                    label: Text(item),
                    backgroundColor: AppColors.surfaceHigh,
                    side: BorderSide.none,
                    labelStyle: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                    onPressed: () {
                      _description.text = item;
                      _notifier.setDescription(item);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _instructions,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _notifier.setInstructions,
              decoration: const InputDecoration(
                labelText: 'Special instructions (optional)',
                hintText: 'e.g. Inspect the prescription before delivering',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            PriceCard(
              quote: quote,
              withInstructions: draft.instructions.trim().isNotEmpty,
              onRetry: () => ref.invalidate(quoteProvider(trip!)),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : Text(_isShopper ? 'Continue' : 'Confirm & Pay'),
          ),
        ],
      ),
    );
  }
}
