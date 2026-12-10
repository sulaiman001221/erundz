import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/places_repository.dart';
import '../models/place_selection.dart';
import '../providers/location_provider.dart';
import '../providers/places_provider.dart';
import '../providers/ride_provider.dart';
import '../providers/saved_places_provider.dart';
import '../utils/app_theme.dart';

enum _Field { pickup, delivery }

/// The first step of asking for a ride, like Uber and Bolt: two stacked
/// fields (where from, where to) joined by a line, with suggestions under
/// them. It fills the pickup with where the phone is, and as soon as both
/// places are chosen the home page moves on to the options.
class RouteEntry extends ConsumerStatefulWidget {
  const RouteEntry({super.key});

  /// How long typing must pause before we ask Google.
  static const debounce = Duration(milliseconds: 300);
  static const minChars = 3;

  @override
  ConsumerState<RouteEntry> createState() => _RouteEntryState();
}

class _RouteEntryState extends ConsumerState<RouteEntry> {
  final _pickupText = TextEditingController();
  final _deliveryText = TextEditingController();
  final _pickupFocus = FocusNode();
  final _deliveryFocus = FocusNode();

  _Field _active = _Field.delivery;
  Timer? _timer;
  int _seq = 0; // the newest search wins; slower, older answers are dropped
  List<PlaceSuggestion> _suggestions = const [];
  bool _searching = false;
  bool _failed = false;
  bool _locating = false;
  bool _samePlace = false;
  bool _suppress = false;

  TextEditingController _text(_Field f) =>
      f == _Field.pickup ? _pickupText : _deliveryText;
  FocusNode _focus(_Field f) =>
      f == _Field.pickup ? _pickupFocus : _deliveryFocus;

  @override
  void initState() {
    super.initState();
    final ride = ref.read(rideProvider);
    _pickupText.text = ride.pickup?.address ?? '';
    _deliveryText.text = ride.delivery?.address ?? '';
    _pickupFocus.addListener(() => _focused(_Field.pickup));
    _deliveryFocus.addListener(() => _focused(_Field.delivery));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ride.pickup == null) {
        _useMyLocation();
      } else {
        _focus(_Field.delivery).requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pickupText.dispose();
    _deliveryText.dispose();
    _pickupFocus.dispose();
    _deliveryFocus.dispose();
    super.dispose();
  }

  void _focused(_Field f) {
    if (!_focus(f).hasFocus || _active == f) return;
    _timer?.cancel();
    _seq++;
    setState(() {
      _active = f;
      _suggestions = const [];
      _searching = false;
    });
    // Coming back to a field that has text shows what matches it again.
    final text = _text(f).text.trim();
    if (text.length >= RouteEntry.minChars && _place(f) == null) _queue(text);
  }

  PlaceSelection? _place(_Field f) {
    final ride = ref.read(rideProvider);
    return f == _Field.pickup ? ride.pickup : ride.delivery;
  }

  void _setPlace(_Field f, PlaceSelection? place) {
    final ride = ref.read(rideProvider.notifier);
    f == _Field.pickup ? ride.setPickup(place) : ride.setDelivery(place);
  }

  void _setText(_Field f, String text) {
    _suppress = true;
    _text(f).text = text;
    _suppress = false;
  }

  void _onChanged(_Field f, String text) {
    if (_suppress) return;
    if (_place(f) != null) _setPlace(f, null); // typing drops the old pick
    _samePlace = false;
    _timer?.cancel();
    _seq++;
    if (text.trim().length < RouteEntry.minChars) {
      setState(() {
        _suggestions = const [];
        _searching = false;
        _failed = false;
      });
      return;
    }
    setState(() => _searching = true);
    _queue(text.trim());
  }

  void _queue(String query) {
    final mine = _seq;
    _timer = Timer(RouteEntry.debounce, () => _search(query, mine));
  }

  Future<void> _search(String query, int mine) async {
    try {
      final results = await ref.read(placesRepositoryProvider).suggest(query);
      if (!mounted || mine != _seq) return;
      setState(() {
        _suggestions = results;
        _searching = false;
        _failed = false;
      });
    } on PlacesException {
      if (!mounted || mine != _seq) return;
      setState(() {
        _suggestions = const [];
        _searching = false;
        _failed = true;
      });
    }
  }

  Future<void> _pick(PlaceSuggestion suggestion) async {
    final f = _active;
    _timer?.cancel();
    final mine = ++_seq;
    setState(() {
      _suggestions = const [];
      _searching = true;
    });
    try {
      final place = await ref.read(placesRepositoryProvider).select(suggestion);
      if (!mounted || mine != _seq) return;
      setState(() {
        _searching = false;
        _failed = false;
      });
      _choose(f, place);
    } on PlacesException {
      if (!mounted || mine != _seq) return;
      // Without coordinates the trip can't be priced.
      setState(() {
        _searching = false;
        _failed = true;
      });
    }
  }

  /// A place is settled on for [f]: show it, then move to what's left to fill.
  void _choose(_Field f, PlaceSelection place) {
    _timer?.cancel();
    _seq++;
    final other = f == _Field.pickup ? _Field.delivery : _Field.pickup;
    if (_place(other)?.placeId == place.placeId) {
      // From and to can't be the same place.
      setState(() {
        _samePlace = true;
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    _setText(f, place.address);
    setState(() {
      _samePlace = false;
      _suggestions = const [];
      _searching = false;
      _failed = false;
    });
    if (_text(other).text.trim().isEmpty) {
      _focus(other).requestFocus();
    } else {
      FocusScope.of(context).unfocus();
    }
    _setPlace(f, place); // with both chosen, the home page moves on
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final me = await ref.read(currentLocationProvider.future);
      final place = me == null
          ? null
          : await ref.read(placesRepositoryProvider).nearest(me.lat, me.lng);
      if (!mounted) return;
      if (place == null) {
        _focus(_Field.pickup).requestFocus();
        return;
      }
      // Only fill it in if the customer hasn't started typing there.
      if (_pickupText.text.trim().isEmpty || _place(_Field.pickup) != null) {
        _choose(_Field.pickup, place);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = ref.watch(rideProvider);
    final saved = ref.watch(savedPlacesProvider).value ?? const [];
    final repo = ref.read(placesRepositoryProvider);
    final inset = MediaQuery.paddingOf(context);
    final empty = _text(_active).text.trim().isEmpty;

    return Material(
      key: const Key('route-entry'),
      color: AppColors.surface,
      child: Padding(
        padding: EdgeInsets.only(top: inset.top),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('route-close'),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: ref.read(rideProvider.notifier).close,
                  ),
                  const Expanded(
                    child: Text(
                      'Your route',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: _Fields(
                pickup: _field(_Field.pickup, 'Pickup location'),
                delivery: _field(_Field.delivery, 'Where to?'),
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(16, 6, 16, 16 + inset.bottom),
                children: [
                  if (_active == _Field.pickup && empty)
                    _Row(
                      key: const Key('use-my-location'),
                      icon: _locating
                          ? Icons.hourglass_top_rounded
                          : Icons.my_location_rounded,
                      title: 'Use my location',
                      subtitle: 'Pick up from where you are now',
                      onTap: _useMyLocation,
                    ),
                  if (empty)
                    for (final s in saved)
                      _Row(
                        key: Key('saved-${s.label}-${_active.name}'),
                        icon: Icons.bookmark_rounded,
                        title: s.label,
                        subtitle: s.place.address,
                        onTap: () => _choose(_active, s.place),
                      ),
                  for (final s in _suggestions)
                    _Row(
                      icon: Icons.place_outlined,
                      title: s.primary,
                      subtitle: s.secondary,
                      onTap: () => _pick(s),
                    ),
                  if (_suggestions.isNotEmpty && repo.requiresGoogleAttribution)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(0, 8, 4, 0),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Image(
                          image: AssetImage(
                            'assets/powered_by_google_on_white.png',
                          ),
                          height: 14,
                        ),
                      ),
                    ),
                  if (_samePlace)
                    const Padding(
                      key: Key('same-place'),
                      padding: EdgeInsets.only(top: 10, left: 4),
                      child: Text(
                        "Pickup and destination can't be the same place.",
                        style: TextStyle(color: AppColors.red, fontSize: 13),
                      ),
                    ),
                  if (_failed)
                    const Padding(
                      padding: EdgeInsets.only(top: 10, left: 4),
                      child: Text(
                        'Suggestions are unavailable right now. Try again in '
                        'a moment: we need them to price your trip.',
                        style: TextStyle(color: AppColors.gray, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
            if (ride.hasTrip)
              Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + inset.bottom),
                child: FilledButton(
                  key: const Key('route-continue'),
                  onPressed: ref.read(rideProvider.notifier).toOptions,
                  child: const Text('Continue'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _field(_Field f, String hint) {
    final place = _place(f);
    final busy = _searching && _active == f;
    return TextField(
      key: Key('route-${f.name}'),
      controller: _text(f),
      focusNode: _focus(f),
      textCapitalization: TextCapitalization.words,
      textInputAction: f == _Field.pickup
          ? TextInputAction.next
          : TextInputAction.done,
      maxLines: 1,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      onChanged: (t) => _onChanged(f, t),
      decoration: InputDecoration(
        hintText: hint,
        filled: false,
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        suffixIcon: busy
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : (place != null
                  ? const Icon(Icons.check_circle, color: AppColors.green)
                  : null),
      ),
    );
  }
}

/// Two fields joined by a line: a ring at the pickup, a square at the end.
class _Fields extends StatelessWidget {
  const _Fields({required this.pickup, required this.delivery});

  final Widget pickup;
  final Widget delivery;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 14,
              child: Column(
                children: [
                  const SizedBox(height: 22),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.text, width: 2.4),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: AppColors.gray,
                    ),
                  ),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppColors.text,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  const SizedBox(height: 22),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  pickup,
                  const Divider(height: 1, color: AppColors.border),
                  delivery,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.background,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: AppColors.text),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.grayText,
                        fontSize: 13.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
