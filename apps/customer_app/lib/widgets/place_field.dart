import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/places_repository.dart';
import '../models/place_selection.dart';
import '../providers/places_provider.dart';
import '../providers/saved_places_provider.dart';
import '../utils/app_theme.dart';

/// Address field with South African suggestions from Google Places.
///
/// Typing searches after a short pause. Picking a suggestion looks up its
/// coordinates and reports them through [onPlaceChanged]; typing again drops
/// the pick. The form only accepts a picked address, unless Places is
/// unreachable, in which case plain text is allowed (without coordinates),
/// except where [requirePlace] is set.
class PlaceField extends ConsumerStatefulWidget {
  const PlaceField({
    super.key,
    required this.controller,
    required this.label,
    required this.onTextChanged,
    required this.onPlaceChanged,
    this.icon = Icons.location_on_outlined,
    this.emptyMessage = 'Please enter an address',
    this.extraValidator,
    this.initialPlace,
    this.requirePlace = false,
    this.offerSaved = true,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String emptyMessage;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<PlaceSelection?> onPlaceChanged;
  final String? Function(String text, PlaceSelection? place)? extraValidator;
  final PlaceSelection? initialPlace;

  /// Coordinates are a must (the trip can't be priced without them).
  final bool requirePlace;

  /// Show the customer's saved places under an empty field.
  final bool offerSaved;

  /// How long typing must pause before we ask Google.
  static const debounce = Duration(milliseconds: 300);

  /// Don't search for fewer characters than this.
  static const minChars = 3;

  @override
  ConsumerState<PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends ConsumerState<PlaceField> {
  final _focus = FocusNode();
  Timer? _timer;
  int _seq = 0; // newest search wins; slower, older answers are dropped
  List<PlaceSuggestion> _suggestions = const [];
  PlaceSelection? _selection;
  bool _searching = false;
  bool _lookupFailed = false;
  bool _suppressChange = false;

  @override
  void initState() {
    super.initState();
    _selection = widget.initialPlace;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    if (_suppressChange) return;
    if (_selection != null) {
      _selection = null;
      widget.onPlaceChanged(null);
    }
    widget.onTextChanged(text);

    _timer?.cancel();
    _seq++;
    if (text.trim().length < PlaceField.minChars) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    final mine = _seq;
    setState(() => _searching = true);
    _timer = Timer(PlaceField.debounce, () => _search(text.trim(), mine));
  }

  Future<void> _search(String query, int mine) async {
    try {
      final results = await ref.read(placesRepositoryProvider).suggest(query);
      if (!mounted || mine != _seq) return;
      setState(() {
        _suggestions = results;
        _searching = false;
        _lookupFailed = false;
      });
    } on PlacesException {
      if (!mounted || mine != _seq) return;
      setState(() {
        _suggestions = const [];
        _searching = false;
        _lookupFailed = true;
      });
    }
  }

  Future<void> _pick(PlaceSuggestion suggestion) async {
    _timer?.cancel();
    final mine = ++_seq;
    setState(() {
      _suggestions = const [];
      _searching = true;
    });
    _focus.unfocus();
    try {
      final place = await ref.read(placesRepositoryProvider).select(suggestion);
      if (!mounted || mine != _seq) return;
      _setText(place.address);
      setState(() {
        _selection = place;
        _searching = false;
        _lookupFailed = false;
      });
      widget.onPlaceChanged(place);
      widget.onTextChanged(place.address);
    } on PlacesException {
      if (!mounted || mine != _seq) return;
      // Couldn't get coordinates: keep the text, allow it as plain text.
      _setText(suggestion.fullText);
      setState(() {
        _selection = null;
        _searching = false;
        _lookupFailed = true;
      });
      widget.onTextChanged(suggestion.fullText);
    }
  }

  /// A saved place already has its coordinates: no lookup needed.
  void _useSaved(PlaceSelection place) {
    _timer?.cancel();
    _seq++;
    _focus.unfocus();
    _setText(place.address);
    setState(() {
      _selection = place;
      _suggestions = const [];
      _searching = false;
      _lookupFailed = false;
    });
    widget.onPlaceChanged(place);
    widget.onTextChanged(place.address);
  }

  void _setText(String text) {
    _suppressChange = true;
    widget.controller.text = text;
    _suppressChange = false;
  }

  String? _validate(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return widget.emptyMessage;
    if (_selection == null && (!_lookupFailed || widget.requirePlace)) {
      return 'Choose an address from the suggestions';
    }
    return widget.extraValidator?.call(text, _selection);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(placesRepositoryProvider);
    final saved = widget.offerSaved && widget.controller.text.isEmpty
        ? ref.watch(savedPlacesProvider).value ?? const []
        : const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          maxLength: 300,
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  null,
          onChanged: _onChanged,
          validator: _validate,
          decoration: InputDecoration(
            labelText: widget.label,
            prefixIcon: Icon(widget.icon, color: AppColors.text),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : (_selection != null
                      ? const Icon(Icons.check_circle, color: AppColors.green)
                      : null),
          ),
        ),
        if (saved.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in saved)
                  ActionChip(
                    key: Key('saved-${s.label}-${widget.label}'),
                    avatar: const Icon(
                      Icons.bookmark_rounded,
                      size: 16,
                      color: AppColors.text,
                    ),
                    label: Text(s.label),
                    backgroundColor: AppColors.surface,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onPressed: () => _useSaved(s.place),
                  ),
              ],
            ),
          ),
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              key: const Key('place-suggestions'),
              color: AppColors.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.border),
              ),
              child: Column(
                children: [
                  for (final s in _suggestions)
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.place_outlined,
                        color: AppColors.gray,
                      ),
                      title: Text(
                        s.primary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: s.secondary.isEmpty
                          ? null
                          : Text(
                              s.secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => _pick(s),
                    ),
                  if (repo.requiresGoogleAttribution)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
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
                ],
              ),
            ),
          ),
        if (_lookupFailed)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              widget.requirePlace
                  ? 'Suggestions are unavailable right now. Try again in a '
                        'moment: we need them to price your trip.'
                  : 'Suggestions are unavailable right now. Type the full '
                        'address.',
              style: const TextStyle(color: AppColors.gray, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
