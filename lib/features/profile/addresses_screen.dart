import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/session.dart';
import '../../core/config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../data/repositories/profile_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../home/contact_draft.dart';
import 'profile_widgets.dart';

/// Адреса доставки `/profile/addresses` (ТЗ v2: метка, адрес, ориентир, точка на карте; до 10 адресов).
class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({super.key});

  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  final Set<String> _busyIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(sessionProvider) == null) return;
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
    });
  }

  Future<void> _run(String id, Future<CustomerProfile> Function() fn, {String? doneKey}) async {
    setState(() => _busyIds.add(id));
    try {
      await fn();
      if (mounted && doneKey != null) showToast(context, context.t(doneKey), tone: ToastTone.success);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _remove(Address a) async {
    final ok = await showConfirmDialog(
      context,
      icon: LucideIcons.mapPin,
      title: context.t('account.removeAddressTitle'),
      text: a.chipLabel,
      confirmLabel: context.t('account.removeAddressConfirm'),
    );
    if (!ok || !mounted) return;
    await _run(a.id, () => ref.read(profileRepoProvider).deleteAddress(a.id), doneKey: 'app.account.addressRemoved');
  }

  Future<void> _openEditor({Address? existing}) async {
    await showAppBottomSheet<void>(
      context,
      title: context.t(existing == null ? 'app.account.addAddress' : 'app.account.editAddress'),
      builder: (_) => _AddressEditorSheet(existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.t('account.tab.addresses'))),
      body: profile == null ? _loginPrompt(context) : _content(context, profile),
    );
  }

  Widget _loginPrompt(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: LucideIcons.mapPin,
          title: context.t('account.loginTitle'),
          text: context.t('account.loginText'),
          actions: [
            AppButton(
              label: context.t('nav.login'),
              icon: LucideIcons.logIn,
              onPressed: () => context.push(AppRoutes.login(next: AppRoutes.addresses)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, CustomerProfile profile) {
    final list = profile.addresses;
    final full = list.length >= AppConst.addressesMax;
    return Column(
      children: [
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: EmptyState(
                      icon: LucideIcons.mapPin,
                      title: context.t('app.account.addressesEmptyTitle'),
                      text: context.t('app.account.addressesEmptyText'),
                    ),
                  ),
                )
              : ListView.separated(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 16),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final a = list[i];
                    return _AddressTile(
                      address: a,
                      busy: _busyIds.contains(a.id),
                      onEdit: () => _openEditor(existing: a),
                      onMakeDefault: () => _run(
                        a.id,
                        () => ref.read(profileRepoProvider).updateAddress(a.id, null, isDefault: true),
                      ),
                      onRemove: () => _remove(a),
                    );
                  },
                ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 12, AppSpacing.page, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (full) ...[
                    Text(
                      context.t('app.account.addressesMax', {'n': AppConst.addressesMax}),
                      textAlign: TextAlign.center,
                      style: AppText.hint,
                    ),
                    const SizedBox(height: 8),
                  ],
                  AppButton(
                    key: const ValueKey('addresses-add-btn'),
                    size: AppButtonSize.lg,
                    label: context.t('app.account.addAddress'),
                    icon: LucideIcons.plus,
                    expand: true,
                    onPressed: full ? null : () => _openEditor(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AddressEditorSheet extends ConsumerStatefulWidget {
  const _AddressEditorSheet({this.existing});

  final Address? existing;

  @override
  ConsumerState<_AddressEditorSheet> createState() => _AddressEditorSheetState();
}

class _AddressEditorSheetState extends ConsumerState<_AddressEditorSheet> {
  AddressDraft? _draft;
  bool _isDefault = false;
  late final _kept = FormDraft<(AddressDraft, bool)>(ref, 'address.${widget.existing?.id ?? 'new'}');
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft == null) {
      final ex = widget.existing;
      if (_kept.value case (final draft, final isDefault)) {
        _draft = draft;
        _isDefault = isDefault;
      } else if (ex != null) {
        _draft = AddressDraft.fromAddress(ex, context);
        _isDefault = ex.isDefault;
      } else {
        _draft = const AddressDraft();
        _isDefault = (ref.read(sessionProvider)?.addresses.isEmpty ?? true);
      }
    }
  }

  void _change(AddressDraft draft, {bool? isDefault}) => setState(() {
    _draft = draft;
    _isDefault = isDefault ?? _isDefault;
    _error = null;
    _kept.keep((draft, _isDefault));
  });

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving) return;
    final err = draft.validate(context);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final input = draft.toInput(context, isDefault: _isDefault);
      final repo = ref.read(profileRepoProvider);
      if (widget.existing == null) {
        await repo.addAddress(
          input.text,
          label: input.label,
          landmark: input.landmark,
          lat: input.lat,
          lng: input.lng,
          isDefault: input.isDefault,
        );
      } else {
        await repo.updateAddress(
          widget.existing!.id,
          input.text,
          label: input.label,
          landmark: input.landmark,
          lat: input.lat,
          lng: input.lng,
          isDefault: input.isDefault,
          includeNulls: true,
        );
      }
      _kept.forget();
      if (!mounted) return;
      showToast(
        context,
        context.t(widget.existing == null ? 'app.account.addressAdded' : 'app.account.addressSaved'),
        tone: ToastTone.success,
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft ?? const AddressDraft();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AddressFields(
          value: draft,
          error: _error,
          enabled: !_saving,
          onChanged: _change,
          onSubmitted: _save,
        ),
        if (widget.existing == null || !widget.existing!.isDefault) ...[
          const SizedBox(height: 8),
          MergeSemantics(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _saving ? null : () => _change(draft, isDefault: !_isDefault),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(context.t('app.account.makeDefaultLabel'), style: AppText.text(size: 14.5, color: AppColors.ink2)),
                    ),
                    Switch.adaptive(value: _isDefault, onChanged: _saving ? null : (v) => _change(draft, isDefault: v)),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        AppButton(
          key: const ValueKey('addr-editor-save'),
          size: AppButtonSize.lg,
          label: context.t('account.save'),
          expand: true,
          loading: _saving,
          onPressed: _save,
        ),
        // начали и передумали: забыть набранное, иначе оно вернётся при следующем открытии
        if (_kept.value != null)
          AppButton(
            key: const ValueKey('addr-editor-cancel'),
            size: AppButtonSize.lg,
            label: context.t('common.cancel'),
            variant: AppButtonVariant.ghost,
            expand: true,
            onPressed: _saving
                ? null
                : () {
                    _kept.forget();
                    Navigator.of(context).pop();
                  },
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _AddressTile extends StatelessWidget {
  const _AddressTile({
    required this.address,
    required this.busy,
    required this.onEdit,
    required this.onMakeDefault,
    required this.onRemove,
  });

  final Address address;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onMakeDefault;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final label = (address.label ?? '').trim();
    final landmark = (address.landmark ?? '').trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: address.isDefault ? AppColors.lapis.withValues(alpha: 0.35) : AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: BrandIcon(LucideIcons.mapPin, size: 20, color: address.isDefault ? AppColors.lapis : AppColors.ink3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label.isNotEmpty || address.isDefault) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (label.isNotEmpty) Text(label, style: AppText.cardTitle.copyWith(fontSize: 15)),
                      if (address.isDefault) AppBadge(label: context.t('account.default'), tone: BadgeTone.lapis),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Text(address.text, style: AppText.text(size: 15, height: 1.4)),
                if (landmark.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    context.t('address.landmarkLine', {'v': landmark}),
                    style: AppText.text(size: 13, color: AppColors.ink3, height: 1.35),
                  ),
                ],
                if (address.hasPoint) ...[
                  const SizedBox(height: 6),
                  AppButton(
                    label: context.t('address.onMap'),
                    icon: LucideIcons.mapPin,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    onPressed: () => StoreLinks.open(context, Uri.tryParse(address.googleMapsUrl!)),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const SizedBox(
              width: 44,
              height: 44,
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(icon: LucideIcons.pencil, tooltip: context.t('app.account.editAddress'), onPressed: onEdit),
                    if (!address.isDefault)
                      AppIconButton(icon: LucideIcons.star, tooltip: context.t('account.makeDefault'), onPressed: onMakeDefault),
                    AppIconButton(icon: LucideIcons.trash2, tooltip: context.t('account.removeAddress'), onPressed: onRemove),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
