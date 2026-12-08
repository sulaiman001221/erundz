import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/place_selection.dart';
import '../models/saved_place.dart';
import '../providers/saved_places_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/place_field.dart';
import '../widgets/sub_page.dart';

class SavedPlacesScreen extends ConsumerWidget {
  const SavedPlacesScreen({super.key});

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    SavedPlace place,
  ) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${place.label}?'),
        content: Text(place.place.address),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ref.read(savedPlacesProvider.notifier).remove(place.id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("We couldn't remove that. Try again.")),
      );
    }
  }

  void _add(BuildContext context, {String? label}) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => AddPlaceScreen(label: label)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(savedPlacesProvider);

    return SubPage(
      title: 'Saved places',
      intro: 'Fill in an address with one tap when you send or receive.',
      children: places.when(
        loading: () => const [Center(child: CircularProgressIndicator())],
        error: (_, _) => [
          TextButton(
            onPressed: () => ref.invalidate(savedPlacesProvider),
            child: const Text("We couldn't load your places. Try again"),
          ),
        ],
        data: (saved) {
          GroupRow row(SavedPlace p, IconData icon) => GroupRow(
            key: Key('place-${p.label}'),
            icon: icon,
            title: p.label,
            subtitle: p.place.address,
            // Tapping picks a new address for the same name.
            onTap: () => _add(context, label: p.label),
            trailing: IconButton(
              tooltip: 'Remove ${p.label}',
              icon: const Icon(Icons.close_rounded, color: AppColors.gray),
              onPressed: () => _remove(context, ref, p),
            ),
          );
          Widget fixed(String label, IconData icon) {
            for (final p in saved) {
              if (p.label == label) return row(p, icon);
            }
            return GroupRow(
              key: Key('add-$label'),
              icon: icon,
              title: 'Add ${label.toLowerCase()}',
              onTap: () => _add(context, label: label),
            );
          }

          return [
            RowGroup(
              rows: [
                fixed(SavedPlace.home, Icons.home_outlined),
                fixed(SavedPlace.work, Icons.work_outline_rounded),
                for (final p in saved)
                  if (p.label != SavedPlace.home && p.label != SavedPlace.work)
                    row(p, Icons.bookmark_outline_rounded),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('add-place'),
              onPressed: () => _add(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add another place'),
            ),
          ];
        },
      ),
    );
  }
}

/// Picks an address and saves it under [label], or under a name the customer
/// types when there's none.
class AddPlaceScreen extends ConsumerStatefulWidget {
  const AddPlaceScreen({super.key, this.label});

  final String? label;

  @override
  ConsumerState<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends ConsumerState<AddPlaceScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.label ?? '');
  final _address = TextEditingController();
  PlaceSelection? _place;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(savedPlacesProvider.notifier)
          .save(_name.text.trim(), _place!);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("We couldn't save that. Try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    return Form(
      key: _formKey,
      child: SubPage(
        title: label == null ? 'New place' : 'Your ${label.toLowerCase()}',
        children: [
          if (label == null) ...[
            TextFormField(
              controller: _name,
              maxLength: 30,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Give this place a name' : null,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: "e.g. Mom's house",
                counterText: '',
              ),
            ),
            const SizedBox(height: 14),
          ],
          PlaceField(
            controller: _address,
            label: 'Address',
            requirePlace: true,
            offerSaved: false,
            onTextChanged: (_) {},
            onPlaceChanged: (p) => _place = p,
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('save-place'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save place'),
          ),
        ],
      ),
    );
  }
}
