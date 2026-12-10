import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/pricing_repository.dart';
import '../models/payment_method.dart';
import '../models/place_selection.dart';
import '../models/request_model.dart';
import '../utils/geo.dart';

/// Where the customer is in asking for a ride, on the home page.
enum RideStep {
  /// Not asking for anything: the home page shows the services.
  idle,

  /// Choosing the pickup and the destination.
  route,

  /// Both are chosen: the options, the price and how to pay.
  options,
}

class RideState {
  const RideState({
    this.step = RideStep.idle,
    this.service = ServiceType.send,
    this.pickup,
    this.delivery,
    this.description = '',
    this.instructions = '',
    this.method = PaymentMethod.card,
  });

  final RideStep step;
  final ServiceType service;
  final PlaceSelection? pickup;
  final PlaceSelection? delivery;
  final String description;
  final String instructions;
  final PaymentMethod method;

  bool get active => step != RideStep.idle;
  bool get hasTrip => pickup != null && delivery != null;

  /// What to price: null until both ends are known.
  (GeoPoint, GeoPoint)? get trip => hasTrip
      ? (
          GeoPoint(pickup!.lat, pickup!.lng),
          GeoPoint(delivery!.lat, delivery!.lng),
        )
      : null;

  bool get hasInstructions => instructions.trim().isNotEmpty;

  /// Everything but the price is filled in.
  bool get ready => hasTrip && description.trim().length >= 3;

  RideState copyWith({
    RideStep? step,
    ServiceType? service,
    PlaceSelection? pickup,
    bool clearPickup = false,
    PlaceSelection? delivery,
    bool clearDelivery = false,
    String? description,
    String? instructions,
    PaymentMethod? method,
  }) => RideState(
    step: step ?? this.step,
    service: service ?? this.service,
    pickup: clearPickup ? null : (pickup ?? this.pickup),
    delivery: clearDelivery ? null : (delivery ?? this.delivery),
    description: description ?? this.description,
    instructions: instructions ?? this.instructions,
    method: method ?? this.method,
  );

  /// The request to save, priced by [quote].
  RequestModel toRequest(Quote quote) => RequestModel(
    service: service,
    pickup: pickup!.address,
    delivery: delivery!.address,
    description: description.trim(),
    instructions: instructions.trim(),
    budgetCents: quote.total(withInstructions: hasInstructions),
    quoteId: quote.id,
    pickupPlace: pickup,
    deliveryPlace: delivery,
    paymentMethod: method,
  );
}

final rideProvider = NotifierProvider<RideNotifier, RideState>(
  RideNotifier.new,
);

class RideNotifier extends Notifier<RideState> {
  @override
  RideState build() => const RideState();

  /// Tapping a service on the home page starts a request.
  void start(ServiceType service) => state = RideState(
    step: RideStep.route,
    service: service,
    method: state.method,
  );

  /// Back to the services; the draft is thrown away (the payment choice is
  /// remembered for next time).
  void close() => state = RideState(method: state.method);

  void setPickup(PlaceSelection? place) {
    state = place == null
        ? state.copyWith(clearPickup: true)
        : state.copyWith(pickup: place);
    _advance();
  }

  void setDelivery(PlaceSelection? place) {
    state = place == null
        ? state.copyWith(clearDelivery: true)
        : state.copyWith(delivery: place);
    _advance();
  }

  /// Both places chosen while choosing the route: on to the options.
  void _advance() {
    if (state.step == RideStep.route && state.hasTrip) {
      state = state.copyWith(step: RideStep.options);
    }
  }

  /// Both places chosen already (they were being changed): on to the options.
  void toOptions() {
    if (state.hasTrip) state = state.copyWith(step: RideStep.options);
  }

  /// From the options, back to changing the places.
  void editRoute() => state = state.copyWith(step: RideStep.route);

  void setDescription(String v) => state = state.copyWith(description: v);
  void setInstructions(String v) => state = state.copyWith(instructions: v);
  void setMethod(PaymentMethod m) => state = state.copyWith(method: m);
}
