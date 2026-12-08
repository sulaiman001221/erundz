import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/pricing_repository.dart';
import '../models/place_selection.dart';
import '../models/request_model.dart';
import '../utils/constants.dart';
import '../utils/money.dart';

class FormDraft {
  const FormDraft({
    this.pickup = '',
    this.delivery = '',
    this.description = '',
    this.instructions = '',
    this.storeName = '',
    this.budget = 80,
    this.pickupPlace,
    this.deliveryPlace,
  });

  final String pickup;
  final String delivery;
  final String description;
  final String instructions;
  final String storeName;

  /// Budget in whole rands (what the slider shows).
  final int budget;

  /// The picked suggestion for each address, or null if the text was typed
  /// freehand or edited after picking.
  final PlaceSelection? pickupPlace;
  final PlaceSelection? deliveryPlace;

  FormDraft copyWith({
    String? pickup,
    String? delivery,
    String? description,
    String? instructions,
    String? storeName,
    int? budget,
    PlaceSelection? pickupPlace,
    bool clearPickupPlace = false,
    PlaceSelection? deliveryPlace,
    bool clearDeliveryPlace = false,
  }) {
    return FormDraft(
      pickup: pickup ?? this.pickup,
      delivery: delivery ?? this.delivery,
      description: description ?? this.description,
      instructions: instructions ?? this.instructions,
      storeName: storeName ?? this.storeName,
      budget: budget ?? this.budget,
      pickupPlace: clearPickupPlace ? null : (pickupPlace ?? this.pickupPlace),
      deliveryPlace: clearDeliveryPlace
          ? null
          : (deliveryPlace ?? this.deliveryPlace),
    );
  }

  /// With a [quote] the price is the server's; the slider value is only used by
  /// Shopper, which sets a spending limit.
  RequestModel toRequest(ServiceType service, {Quote? quote}) => RequestModel(
    service: service,
    pickup: pickup.trim(),
    delivery: delivery.trim(),
    description: description.trim(),
    instructions: instructions.trim(),
    storeName: storeName.trim(),
    budgetCents:
        quote?.total(withInstructions: instructions.trim().isNotEmpty) ??
        randsToCents(budget),
    quoteId: quote?.id,
    pickupPlace: pickupPlace,
    deliveryPlace: deliveryPlace,
  );
}

/// One draft per service. Auto-disposed so leaving a form discards the draft.
final formProvider = NotifierProvider.autoDispose
    .family<FormNotifier, FormDraft, ServiceType>(FormNotifier.new);

class FormNotifier extends Notifier<FormDraft> {
  FormNotifier(this.service);

  final ServiceType service;

  @override
  FormDraft build() => const FormDraft(budget: AppConstants.budgetDefault);

  void setPickup(String v) => state = state.copyWith(pickup: v);
  void setDelivery(String v) => state = state.copyWith(delivery: v);
  void setDescription(String v) => state = state.copyWith(description: v);
  void setInstructions(String v) => state = state.copyWith(instructions: v);
  void setStoreName(String v) => state = state.copyWith(storeName: v);
  void setBudget(int v) => state = state.copyWith(budget: v);

  /// Typing in the field drops the previous pick; picking sets it again.
  void setPickupPlace(PlaceSelection? p) => state = p == null
      ? state.copyWith(clearPickupPlace: true)
      : state.copyWith(pickupPlace: p);
  void setDeliveryPlace(PlaceSelection? p) => state = p == null
      ? state.copyWith(clearDeliveryPlace: true)
      : state.copyWith(deliveryPlace: p);
}
