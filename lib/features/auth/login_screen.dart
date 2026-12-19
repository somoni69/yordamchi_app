import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../router.dart';
import '../../shared/widgets/logo.dart';
import '../../shared/widgets/toast.dart';
import 'otp_form.dart';

/// Вход по номеру `/login?next=` (зеркало web pages/login/login-page.tsx).
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, this.next});

  /// Куда перейти после входа (только внутренний путь).
  final String? next;

  String get _target {
    final n = next;
    if (n != null && n.startsWith('/') && !n.startsWith('//') && !n.startsWith('/login')) return n;
    return AppRoutes.profile;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.t('common.close'),
          icon: const NavCircleIcon(LucideIcons.x),
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        shape: const Border(),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const LogoMark(size: 48),
                  const SizedBox(height: 20),
                  Text(context.t('login.kicker'), style: AppText.handnote.copyWith(fontSize: 26, height: 1)),
                  const SizedBox(height: 6),
                  Text(context.t('login.title'), style: AppText.pageTitle),
                  const SizedBox(height: 8),
                  Text(context.t('login.subtitle'), style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45)),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      border: Border.all(color: AppColors.line),
                      boxShadow: AppShadows.card,
                    ),
                    child: OtpForm(
                      onSuccess: (_) {
                        showToast(context, context.t('app.account.loggedIn'), tone: ToastTone.success);
                        context.go(_target);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
