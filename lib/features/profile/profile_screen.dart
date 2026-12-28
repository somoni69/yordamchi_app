import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/push/push_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../data/models/settings.dart';
import '../../data/repositories/auth_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../data/repositories/settings_repo.dart';
import '../../router.dart';
import '../../shared/widgets/app_bottom_sheet.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text_field.dart';
import '../../shared/widgets/icon3d.dart';
import '../../shared/widgets/toast.dart';
import '../auth/otp_form.dart';
import 'profile_widgets.dart';

/// Версия приложения (передаётся при сборке `--dart-define=APP_VERSION=1.2.3+4`).
const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.1.0');

/// Инфо-страницы в меню профиля. «Контакты» сюда не входят: они — отдельный блок
/// с кнопками (позвонить, почта, адрес), а CMS-страница `contacts` — только запасной вариант.
const List<(String, IconData)> infoPages = [
  ('delivery', LucideIcons.truck),
  ('vacancies', LucideIcons.bike),
  ('privacy', LucideIcons.shieldCheck),
  ('offer', LucideIcons.fileText),
];

/// Профиль (вкладка) — зеркало web account Profile tab + меню приложения.
/// Гость / нет сессии → янтарный блок и вход по SMS. Вошёл → имя и телефон. Язык и уведомления — в шторке «Настройки».
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Обновить профиль с сервера (тихо).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(sessionProvider) == null) return;
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
    });
  }

  Future<void> _logout() async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('app.account.logoutConfirmTitle'),
      icon: LucideIcons.logOut,
      text: context.t('app.account.logoutConfirmText'),
      confirmLabel: context.t('account.logout'),
      danger: false,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final token = ref.read(pushServiceProvider).token;
    await ref.read(authRepoProvider).logout(pushToken: token);
    await ref.read(deliveryPrefsProvider.notifier).clear();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, context.t('app.account.loggedOut'));
    context.go(AppRoutes.home);
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context,
      title: context.t('account.deleteTitle'),
      text: context.t('account.deleteText'),
      confirmLabel: context.t('account.deleteConfirm'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepoProvider).deleteAccount();
      await ref.read(deliveryPrefsProvider.notifier).clear();
      if (!mounted) return;
      showToast(context, context.t('app.account.deleted'));
      context.go(AppRoutes.home);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider);
    final verified = profile != null && !profile.isGuest;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(AppSpacing.page, 20, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Text(context.t('account.title'), style: AppText.pageTitle),
            const SizedBox(height: 20),
            if (profile != null) ...[
              _ProfileCard(profile: profile),
              if (!verified) const SizedBox(height: 14),
            ],
            if (!verified)
              _GuestBlock(onSuccess: () => showToast(context, context.t('app.account.loggedIn'), tone: ToastTone.success)),
            const SizedBox(height: 24),
            MenuGroup(
              children: [
                MenuRow(
                  icon: LucideIcons.receiptText,
                  label: context.t('app.flow.orders.title'),
                  onTap: () => context.push(AppRoutes.orders),
                ),
                MenuRow(
                  icon: LucideIcons.wrench,
                  label: context.t('account.tab.requests'),
                  onTap: () => context.push(AppRoutes.requests),
                ),
                if (profile != null)
                  MenuRow(
                    icon: LucideIcons.mapPin,
                    label: context.t('app.account.addresses'),
                    subtitle: profile.defaultAddress?.chipLabel,
                    onTap: () => context.push(AppRoutes.addresses),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            MenuGroup(
              title: context.t('app.account.help'),
              children: [
                MenuRow(
                  icon: LucideIcons.fileText,
                  label: context.t('app.account.docs'),
                  subtitle: context.t('app.account.docsHint'),
                  onTap: () => showDocsSheet(context),
                ),
                MenuRow(icon: LucideIcons.settings, label: context.t('app.account.settings'), onTap: () => showSettingsSheet(context)),
              ],
            ),
            const SizedBox(height: 24),
            const _StoreContacts(),
            if (verified) ...[
              const SizedBox(height: 24),
              MenuGroup(
                children: [
                  MenuRow(icon: LucideIcons.logOut, label: context.t('account.logout'), showChevron: false, onTap: _busy ? null : _logout),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: AppButton(
                  label: context.t('account.delete'),
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.sm,
                  icon: LucideIcons.trash2,
                  onPressed: _busy ? null : _delete,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Center(
              child: Text(
                '${context.t('brand.name')} · ${context.t('app.account.version', {'v': appVersion})}',
                textAlign: TextAlign.center,
                style: tabular(AppText.caption),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Гость: короткий блок «подтвердите номер» — одна плашка, внутри сразу поле и кнопка.
class _GuestBlock extends StatelessWidget {
  const _GuestBlock({required this.onSuccess});

  final VoidCallback onSuccess;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon3D(Art.phone, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.t('account.guestTitle'), style: AppText.cardTitle.copyWith(color: AppColors.amber)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(context.t('app.account.guestText'), style: AppText.text(size: 13.5, color: AppColors.ink2, height: 1.4)),
          const SizedBox(height: 12),
          OtpForm(compact: true, onSuccess: (_) => onSuccess()),
        ],
      ),
    );
  }
}

/// Карточка профиля: аватар, имя и телефон для заказов одной строкой; правка в шторке без SMS.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});

  final CustomerProfile profile;

  @override
  Widget build(BuildContext context) {
    final name = (profile.name ?? '').trim();
    final phone = profile.effectivePhoneFormatted.isNotEmpty
        ? profile.effectivePhoneFormatted
        : (profile.effectivePhone != null ? phoneMask(profile.effectivePhone!) : context.t('account.noPhone'));
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showEditNameSheet(context, profile),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            children: [
              const Icon3D(Art.user, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isNotEmpty ? name : context.t('app.account.addName'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.cardTitle.copyWith(color: name.isNotEmpty ? AppColors.ink : AppColors.lapis),
                    ),
                    const SizedBox(height: 2),
                    Text(phone, style: tabular(AppText.text(size: 14, color: AppColors.ink3))),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.t('app.account.editName'),
                icon: const Icon(LucideIcons.pencil, size: 20, color: AppColors.ink3),
                onPressed: () => showEditNameSheet(context, profile),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showEditNameSheet(BuildContext context, CustomerProfile profile) => showAppBottomSheet<void>(
  context,
  title: context.t('app.account.editName'),
  builder: (_) => _EditProfileForm(profile: profile),
);

class _EditProfileForm extends ConsumerStatefulWidget {
  const _EditProfileForm({required this.profile});

  final CustomerProfile profile;

  @override
  ConsumerState<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends ConsumerState<_EditProfileForm> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final String _initialName;
  late final String _initialPhone;
  String? _phoneError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initialName = (widget.profile.name ?? '').trim();
    final ph = widget.profile.effectivePhoneFormatted.isNotEmpty
        ? widget.profile.effectivePhoneFormatted
        : (widget.profile.effectivePhone != null ? phoneMask(widget.profile.effectivePhone!) : '+992 ');
    _initialPhone = ph;
    _name = TextEditingController(text: _initialName);
    _phone = TextEditingController(text: ph);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _nameChanged => _name.text.trim().isNotEmpty && _name.text.trim() != _initialName;
  bool get _phoneChanged => _phone.text.trim() != _initialPhone.trim() && _phone.text.replaceAll(RegExp(r'\D'), '').length > 3;
  bool get _canSave => _nameChanged || _phoneChanged;

  Future<void> _save() async {
    if (!_canSave) return;
    final bad = _phoneChanged ? phoneError(context, _phone.text) : null;
    if (bad != null) {
      setState(() => _phoneError = bad);
      return;
    }
    setState(() {
      _saving = true;
      _phoneError = null;
    });
    try {
      await ref.read(profileRepoProvider).update(
        name: _nameChanged ? _name.text.trim() : null,
        phone: _phoneChanged ? _phone.text.trim() : null,
      );
      if (!mounted) return;
      await ref.read(deliveryPrefsProvider.notifier).save(
        name: _nameChanged ? _name.text.trim() : null,
        phone: _phoneChanged ? _phone.text.trim() : null,
      );
      if (!mounted) return;
      showToast(context, context.t('account.saved'), tone: ToastTone.success);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verifiedPhone = widget.profile.phoneFormatted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _name,
          label: context.t('account.name'),
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        AppTextField(
          key: const ValueKey('profile-contact-phone'),
          controller: _phone,
          label: context.t('chat.phone'),
          hint: context.t('app.account.phoneHint'),
          error: _phoneError,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [PhoneInputFormatter()],
          style: tabular(AppText.input),
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _phoneError = null),
          onSubmitted: (_) => _save(),
        ),
        if (verifiedPhone.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            context.t('app.account.phoneVerified', {'phone': verifiedPhone}),
            style: tabular(AppText.caption),
          ),
        ],
        const SizedBox(height: 14),
        AppButton(
          size: AppButtonSize.lg,
          label: context.t('account.save'),
          expand: true,
          loading: _saving,
          onPressed: _canSave ? _save : null,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// «Условия и документы»: доставка и оплата, конфиденциальность, оферта — одной шторкой.
Future<void> showDocsSheet(BuildContext context) => showAppBottomSheet<void>(
  context,
  title: context.t('app.account.docs'),
  builder: (sheet) => MenuGroup(
    children: [
      for (final (slug, icon) in infoPages)
        MenuRow(
          icon: icon,
          label: context.t('info.$slug'),
          onTap: () {
            Navigator.of(sheet).pop();
            context.push(AppRoutes.info(slug));
          },
        ),
    ],
  ),
);

/// Настройки (язык, уведомления) — в отдельной шторке, открывается из меню профиля.
Future<void> showSettingsSheet(BuildContext context) =>
    showAppBottomSheet<void>(context, titleBuilder: (ctx) => ctx.t('app.account.settings'), builder: (_) => const SettingsSheetBody());

class SettingsSheetBody extends ConsumerStatefulWidget {
  const SettingsSheetBody({super.key});

  @override
  ConsumerState<SettingsSheetBody> createState() => _SettingsSheetBodyState();
}

class _SettingsSheetBodyState extends ConsumerState<SettingsSheetBody> {
  final Set<String> _pending = {};

  Future<void> _setLang(AppLang lang) async {
    final hadSession = ref.read(sessionProvider) != null;
    await ref.read(localeProvider.notifier).set(lang);
    if (!hadSession) return;
    try {
      await ref.read(profileRepoProvider).update(lang: lang.code);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    }
  }

  Future<void> _toggle(String key, bool value) async {
    setState(() => _pending.add(key));
    try {
      final repo = ref.read(profileRepoProvider);
      if (key == 'notifyStatus') {
        final push = ref.read(pushServiceProvider);
        final denied = value && !await push.requestPermission() && await push.isDenied();
        await repo.update(notifyStatus: value);
        if (denied && mounted) showToast(context, context.t('app.account.pushDenied'), duration: const Duration(seconds: 15));
      } else {
        await repo.update(notifyPromos: value);
      }
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _pending.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(localeProvider);
    final p = ref.watch(sessionProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.t('account.language'), style: AppText.groupLabel),
        const SizedBox(height: 10),
        LanguageSegments(value: lang, onChanged: _setLang),
        if (p != null) ...[
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          Text(context.t('account.notifications'), style: AppText.groupLabel),
          const SizedBox(height: 4),
          _SwitchRow(
            label: context.t('account.notifyStatus'),
            value: p.notifyStatus,
            busy: _pending.contains('notifyStatus'),
            onChanged: (v) => _toggle('notifyStatus', v),
          ),
          _SwitchRow(
            label: context.t('account.notifyPromos'),
            value: p.notifyPromos,
            busy: _pending.contains('notifyPromos'),
            onChanged: (v) => _toggle('notifyPromos', v),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.value, required this.busy, required this.onChanged});

  final String label;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: AppText.text(size: 15, color: AppColors.ink2)),
              ),
              Switch.adaptive(value: value, onChanged: busy ? null : onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

/// Контакты магазина из /settings/public: позвонить, Telegram, WhatsApp, Instagram, почта.
class _StoreContacts extends ConsumerWidget {
  const _StoreContacts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicSettingsProvider);
    if (async.isLoading && !async.hasValue) return const SizedBox.shrink();
    final settings = async.value;
    final rows = settings == null ? const <Widget>[] : _rows(context, settings);
    return MenuGroup(
      title: context.t('footer.contacts'),
      children: rows.isNotEmpty
          ? rows
          // Контакты магазина не загрузились — ведём на текстовую страницу «Контакты».
          : [MenuRow(icon: LucideIcons.phone, label: context.t('info.contacts'), onTap: () => context.push(AppRoutes.info('contacts')))],
    );
  }

  List<Widget> _rows(BuildContext context, PublicSettings settings) {
    final s = settings.store;
    final hours = formatWorkHours(
      [for (final w in settings.workHours) (day: w.day, enabled: w.enabled, open: w.open, close: w.close)],
      dailyLabel: context.t('footer.daily'),
      dayNames: context.t('footer.days').split(','),
    );
    return [
      if (s.phone.isNotEmpty)
        MenuRow(
          icon: LucideIcons.phone,
          label: context.t('app.account.call'),
          subtitle: s.phone,
          tone: AppColors.leaf,
          toneBg: AppColors.leafSoft,
          onTap: () => StoreLinks.open(context, StoreLinks.phone(s.phone)),
        ),
      if (hours.isNotEmpty)
        MenuRow(
          icon: LucideIcons.clock,
          label: context.t('footer.hours'),
          subtitle: hours.join('\n'),
          showChevron: false,
        ),
      if (s.telegram.isNotEmpty)
        MenuRow(
          icon: LucideIcons.send,
          label: 'Telegram',
          subtitle: StoreLinks.handle(s.telegram),
          onTap: () => StoreLinks.open(context, StoreLinks.telegram(s.telegram)),
        ),
      if (s.whatsapp.isNotEmpty)
        MenuRow(
          icon: LucideIcons.messageCircle,
          label: 'WhatsApp',
          subtitle: StoreLinks.handle(s.whatsapp),
          onTap: () => StoreLinks.open(context, StoreLinks.whatsapp(s.whatsapp)),
        ),
      if (s.instagram.isNotEmpty)
        MenuRow(
          icon: LucideIcons.camera,
          label: 'Instagram',
          subtitle: StoreLinks.handle(s.instagram),
          onTap: () => StoreLinks.open(context, StoreLinks.instagram(s.instagram)),
        ),
      if (s.email.isNotEmpty)
        MenuRow(icon: LucideIcons.mail, label: s.email, onTap: () => StoreLinks.open(context, StoreLinks.email(s.email))),
      if (s.address.isNotEmpty) MenuRow(icon: LucideIcons.store, label: s.address, showChevron: false),
    ];
  }
}
