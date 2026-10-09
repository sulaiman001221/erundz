import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/request_model.dart';
import '../utils/mock_data.dart';
import 'service_provider.dart';

class FormDraft {
  const FormDraft({
    this.pickup = '',
    this.delivery = '',
    this.description = '',
    this.instructions = '',
    this.storeName = '',
    this.budget = 80,
  });

  final String pickup;
  final String delivery;
  final String description;
  final String instructions;
  final String storeName;
  final int budget;

  FormDraft copyWith({
    String? pickup,
    String? delivery,
    String? description,
    String? instructions,
    String? storeName,
    int? budget,
  }) {
    return FormDraft(
      pickup: pickup ?? this.pickup,
      delivery: delivery ?? this.delivery,
      description: description ?? this.description,
      instructions: instructions ?? this.instructions,
      storeName: storeName ?? this.storeName,
      budget: budget ?? this.budget,
    );
  }

  RequestModel toRequest(ServiceType service) => RequestModel(
    service: service,
    pickup: pickup.trim(),
    delivery: delivery.trim(),
    description: description.trim(),
    instructions: instructions.trim(),
    storeName: storeName.trim(),
    budget: budget,
  );
}

/// One draft per service. Auto-disposed so leaving a form discards the draft.
final formProvider = NotifierProvider.autoDispose
    .family<FormNotifier, FormDraft, ServiceType>(FormNotifier.new);

class FormNotifier extends Notifier<FormDraft> {
  FormNotifier(this.service);

  final ServiceType service;

  @override
  FormDraft build() {
    // Receive: the customer is the one being delivered to, so default the
    // delivery address to their own location.
    final delivery = service == ServiceType.receive
        ? ref.read(userProvider).location
        : '';
    return FormDraft(delivery: delivery, budget: MockData.budgetPresets[1]);
  }

  void setPickup(String v) => state = state.copyWith(pickup: v);
  void setDelivery(String v) => state = state.copyWith(delivery: v);
  void setDescription(String v) => state = state.copyWith(description: v);
  void setInstructions(String v) => state = state.copyWith(instructions: v);
  void setStoreName(String v) => state = state.copyWith(storeName: v);
  void setBudget(int v) => state = state.copyWith(budget: v);
}
