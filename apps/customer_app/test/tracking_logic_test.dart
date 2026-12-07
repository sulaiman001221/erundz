import 'package:erundz/models/order_model.dart';
import 'package:erundz/models/tracking_models.dart';
import 'package:erundz/utils/geo.dart';
import 'package:flutter_test/flutter_test.dart';

const cosmoCity = GeoPoint(-25.9406, 27.9686);
const sandton = GeoPoint(-26.1076, 28.0567);

OrderModel _order({
  String status = 'pending',
  PaymentStatus payment = PaymentStatus.paid,
}) => OrderModel(
  id: 'o',
  requestId: 'r',
  status: status,
  paymentStatus: payment,
  customerAmountCents: 8000,
);

void main() {
  group('distance and ETA', () {
    test('distance is symmetric and about right', () {
      final km = distanceKm(cosmoCity, sandton);
      expect(km, closeTo(20.6, 0.5));
      expect(distanceKm(sandton, cosmoCity), closeTo(km, 1e-9));
      expect(distanceKm(cosmoCity, cosmoCity), 0);
    });

    test('ETA rounds up, never says 0 minutes', () {
      expect(etaMinutes(0), 1);
      expect(etaMinutes(0.2), 1);
      expect(etaMinutes(15), 30); // 30 km/h
      expect(etaMinutes(15.1), 31);
    });

    test('distances read naturally', () {
      expect(formatDistance(0.35), '350 m');
      expect(formatDistance(0.9996), '1000 m');
      expect(formatDistance(1.04), '1.0 km');
      expect(formatDistance(20.64), '20.6 km');
    });

    test('every ETA line is labelled approx.', () {
      final onTheWay = etaLabel(
        stage: OrderStage.onTheWay,
        rider: const GeoPoint(-26.0, 28.0),
        pickup: cosmoCity,
        delivery: sandton,
      )!;
      expect(onTheWay, startsWith('Arriving in approx.'));
      expect(onTheWay, contains('away'));

      final heading = etaLabel(
        stage: OrderStage.accepted,
        rider: const GeoPoint(-25.94, 27.97),
        pickup: cosmoCity,
        delivery: sandton,
      )!;
      expect(heading, contains('from pickup'));
      expect(heading, contains('approx.'));
    });

    test('lines before a position exists, and after delivery', () {
      expect(etaLabel(stage: OrderStage.paid), 'Finding a rider near you...');
      expect(etaLabel(stage: OrderStage.accepted), isNotNull);
      expect(etaLabel(stage: OrderStage.onTheWay), 'Your item is on its way.');
      expect(etaLabel(stage: OrderStage.delivered), 'Delivered.');
      expect(etaLabel(stage: OrderStage.completed), 'Delivered.');
    });

    test('no ETA for unpaid or cancelled orders', () {
      for (final s in [
        OrderStage.unpaid,
        OrderStage.cancelled,
        OrderStage.refundDue,
      ]) {
        expect(etaLabel(stage: s, rider: sandton, delivery: sandton), isNull);
      }
    });
  });

  group('smooth marker movement', () {
    test('lerp clamps and hits both ends', () {
      expect(lerpGeo(cosmoCity, sandton, 0), cosmoCity);
      expect(lerpGeo(cosmoCity, sandton, 1), sandton);
      expect(lerpGeo(cosmoCity, sandton, -3), cosmoCity);
      expect(lerpGeo(cosmoCity, sandton, 9), sandton);
      final mid = lerpGeo(cosmoCity, sandton, 0.5);
      expect(mid.lat, closeTo((cosmoCity.lat + sandton.lat) / 2, 1e-12));
    });

    test('the first position appears in place, later ones are glided to', () {
      final glide = MarkerGlide();
      expect(glide.shown, isNull);
      glide.moveTo(cosmoCity);
      expect(glide.shown, cosmoCity);

      glide.moveTo(sandton);
      expect(glide.shown, cosmoCity, reason: 'does not jump on arrival');
      expect(glide.update(0.5), lerpGeo(cosmoCity, sandton, 0.5));
      expect(glide.update(1), sandton);
    });

    test('a new target mid-glide starts from where the marker is drawn', () {
      final glide = MarkerGlide()..moveTo(cosmoCity);
      glide.moveTo(sandton);
      final halfway = glide.update(0.5)!;

      const next = GeoPoint(-26.2, 28.2);
      glide.moveTo(next);
      expect(glide.update(0), halfway, reason: 'no snap back to the old start');
      expect(glide.update(1), next);
    });

    test('the camera fits both points', () {
      final far = cameraToFit(cosmoCity, sandton);
      expect(far.center.lat, closeTo(-26.024, 0.001));
      expect(far.zoom, inInclusiveRange(8, 12));

      final same = cameraToFit(cosmoCity, cosmoCity);
      expect(same.zoom, 15);
      expect(
        cameraToFit(cosmoCity, const GeoPoint(10, 40)).zoom,
        greaterThanOrEqualTo(3),
      );
    });
  });

  group('order stage', () {
    test('unpaid, then paid, then the rider flow', () {
      expect(_order(payment: PaymentStatus.pending).stage, OrderStage.unpaid);
      expect(_order().stage, OrderStage.paid);
      expect(_order(status: 'accepted').stage, OrderStage.accepted);
      expect(_order(status: 'picked_up').stage, OrderStage.pickedUp);
      expect(_order(status: 'on_the_way').stage, OrderStage.onTheWay);
      expect(_order(status: 'delivered').stage, OrderStage.delivered);
      expect(_order(status: 'completed').stage, OrderStage.completed);
    });

    test('cancelled orders, with and without a refund owed', () {
      expect(
        _order(status: 'cancelled', payment: PaymentStatus.pending).stage,
        OrderStage.cancelled,
      );
      expect(
        _order(status: 'cancelled', payment: PaymentStatus.refundDue).stage,
        OrderStage.refundDue,
      );
    });

    test('the flow is in the same order as the server enforces', () {
      expect(OrderStage.flow.map((s) => s.eventStatus), [
        'paid',
        'accepted',
        'picked_up',
        'on_the_way',
        'delivered',
        'completed',
      ]);
      expect(OrderStage.onTheWay.flowIndex, 3);
      expect(OrderStage.unpaid.flowIndex, -1);
      expect(OrderStage.accepted.riderActive, isTrue);
      expect(OrderStage.delivered.riderActive, isFalse);
    });
  });

  group('rows from the database', () {
    test('order event', () {
      final e = OrderEvent.fromJson({
        'status': 'on_the_way',
        'created_at': '2026-11-24T10:15:30.123456+00:00',
      });
      expect(e.status, 'on_the_way');
      expect(e.createdAt.toUtc().minute, 15);
    });

    test('provider location, with and without heading', () {
      final withHeading = ProviderLocation.fromJson({
        'order_id': 'o',
        'provider_id': 'p',
        'lat': -26.1,
        'lng': 28,
        'heading': 90,
        'updated_at': '2026-11-24T10:15:30+00:00',
      });
      expect(withHeading.lat, -26.1);
      expect(withHeading.lng, 28.0);
      expect(withHeading.heading, 90.0);

      final without = ProviderLocation.fromJson({
        'order_id': 'o',
        'provider_id': 'p',
        'lat': 0,
        'lng': 0,
        'heading': null,
        'updated_at': '2026-11-24T10:15:30+00:00',
      });
      expect(without.heading, isNull);
    });

    test('order carries its provider once assigned', () {
      final o = OrderModel.fromJson({
        'id': 'o',
        'request_id': 'r',
        'status': 'accepted',
        'payment_status': 'paid',
        'customer_amount': 8000,
        'provider_id': 'p',
      });
      expect(o.providerId, 'p');
      expect(o.stage, OrderStage.accepted);
    });
  });
}
