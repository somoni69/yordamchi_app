import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n/i18n.dart';
import 'features/auth/login_screen.dart';
import 'features/cart/cart_controller.dart';
import 'features/cart/cart_screen.dart';
import 'features/catalog/catalog_screen.dart';
import 'features/catalog/category_products_screen.dart';
import 'features/catalog/product_screen.dart';
import 'features/catalog/promo_screen.dart';
import 'features/catalog/section_screen.dart';
import 'features/chat/chat_controller.dart';
import 'features/chat/chat_screen.dart';
import 'features/home/home_screen.dart';
import 'features/orders/order_screen.dart';
import 'features/orders/orders_screen.dart';
import 'features/profile/addresses_screen.dart';
import 'features/profile/info_page_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/requests/request_screen.dart';
import 'features/requests/requests_screen.dart';
import 'features/selection/selection_screen.dart';
import 'shared/widgets/icon3d.dart';
import 'shared/widgets/liquid_glass_bottom_bar.dart';

/// Корневой навигатор (полноэкранные маршруты, шторки поверх нижней навигации).
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Пути. Вкладки: Бланк (главная), Чат, Каталог, Корзина, Профиль (+ Заказы).
class AppRoutes {
  AppRoutes._();

  /// Главная — поле списка (решение заказчика 23.12.2026).
  static const home = '/';

  /// Прежний адрес бланка: ссылки баннеров, ведёт на главную.
  static const blank = '/blank';

  /// Вкладка «Чат». Поверх вкладок (push, экран заказа) — [chat].
  static const chatTab = '/messages';
  static String blankAdd(String q) => '/?add=${Uri.encodeComponent(q.trim())}';
  static const catalog = '/catalog';
  static const promo = '/promo';
  static String section(String slug, {String? kind}) {
    final base = '/section/${Uri.encodeComponent(slug)}';
    return (kind == null || kind.isEmpty) ? base : '$base?kind=${Uri.encodeComponent(kind)}';
  }
  static String category(String slug) => '/catalog/${Uri.encodeComponent(slug)}';
  static String product(String slug) => '/product/${Uri.encodeComponent(slug)}';
  static const cart = '/cart';
  static const orders = '/orders';
  static String order(String id) => '/orders/${Uri.encodeComponent(id)}';
  static const requests = '/requests';
  static String request(String id) => '/requests/${Uri.encodeComponent(id)}';
  static String selection(String token) => '/s/${Uri.encodeComponent(token)}';
  static const profile = '/profile';
  static const addresses = '/profile/addresses';
  static String login({String? next}) => next == null || next.isEmpty ? '/login' : '/login?next=${Uri.encodeComponent(next)}';
  /// [draft] — заготовка в поле ввода: «По заявке №…».
  static String chat({String? orderId, String? draft}) {
    final q = {if ((orderId ?? '').isNotEmpty) 'orderId': orderId!, if ((draft ?? '').isNotEmpty) 'draft': draft!};
    return q.isEmpty ? '/chat' : '/chat?${[for (final e in q.entries) '${e.key}=${Uri.encodeComponent(e.value)}'].join('&')}';
  }

  static String info(String slug) => '/info/${Uri.encodeComponent(slug)}';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    debugLogDiagnostics: false,
    routes: [
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) => FadeBranches(currentIndex: shell.currentIndex, children: children),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, s) => HomeScreen(initialAdd: s.uri.queryParameters['add']),
              ),
              GoRoute(path: '/blank', redirect: (_, s) => Uri(path: '/', query: s.uri.hasQuery ? s.uri.query : null).toString()),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/messages', builder: (_, _) => const ChatScreen(isRootTab: true))],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/catalog',
                builder: (_, s) => CatalogScreen(
                  initialQuery: s.uri.queryParameters['q'],
                  initialPromo: s.uri.queryParameters['promo'] == '1',
                  initialSort: s.uri.queryParameters['sort'],
                ),
                routes: [
                  GoRoute(
                    path: ':slug',
                    builder: (_, s) => CategoryProductsScreen(slug: s.pathParameters['slug']!),
                  ),
                ],
              ),
              GoRoute(
                path: '/section/:slug',
                builder: (_, s) => SectionScreen(
                  slug: s.pathParameters['slug']!,
                  initialCategory: s.uri.queryParameters['category'],
                  initialQuery: s.uri.queryParameters['q'],
                  initialSort: s.uri.queryParameters['sort'],
                  initialKind: s.uri.queryParameters['kind'],
                ),
              ),
              GoRoute(
                path: '/product/:slug',
                builder: (_, s) => ProductScreen(slug: s.pathParameters['slug']!),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/cart', builder: (_, _) => const CartScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
                routes: [GoRoute(path: 'addresses', builder: (_, _) => const AddressesScreen())],
              ),
              GoRoute(
                path: '/orders',
                builder: (_, _) => const OrdersScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, s) => OrderScreen(id: s.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: '/requests',
                builder: (_, _) => const RequestsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, s) => RequestScreen(id: s.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/s/:token',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => SelectionScreen(token: s.pathParameters['token']!),
      ),
      GoRoute(
        path: '/login',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => LoginScreen(next: s.uri.queryParameters['next']),
      ),
      GoRoute(
        path: '/chat',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => ChatScreen(orderId: s.uri.queryParameters['orderId'], draft: s.uri.queryParameters['draft']),
      ),
      GoRoute(
        path: '/promo',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const PromoScreen(),
      ),
      GoRoute(
        path: '/info/:slug',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => InfoPageScreen(slug: s.pathParameters['slug']!),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _Tab {
  const _Tab(this.icon, this.labelKey);

  /// Имя объёмной иконки (Art).
  final String icon;
  final String labelKey;
}

const _tabs = [
  _Tab(Art.note, 'app.nav.blank'),
  _Tab(Art.chat, 'app.nav.chat'),
  _Tab(Art.grid, 'app.nav.catalog'),
  _Tab(Art.basket, 'app.nav.cart'),
  _Tab(Art.user, 'app.nav.profile'),
];

const _chatTabIndex = 1;
const _catalogTabIndex = 2;
const _cartTabIndex = 3;

/// Оболочка вкладок с нижней навигацией.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  void _syncChatActive(int index) {
    final active = index == _chatTabIndex;
    ref.read(chatActiveProvider.notifier).setActive(active);
    if (active) ref.read(chatUnreadCountProvider.notifier).reset();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncChatActive(widget.shell.currentIndex);
    });
  }

  @override
  void didUpdateWidget(covariant AppShell old) {
    super.didUpdateWidget(old);
    if (old.shell.currentIndex != widget.shell.currentIndex) {
      final leftCatalog = old.shell.currentIndex == _catalogTabIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncChatActive(widget.shell.currentIndex);
        if (leftCatalog) ref.read(catalogLeftProvider.notifier).bump();
      });
    }
  }

  void _onTap(int index) {
    _syncChatActive(index);
    widget.shell.goBranch(index, initialLocation: index == widget.shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    // «Назад» (кнопка/жест) на корне любой вкладки, кроме «Главной», возвращает на «Главную»,
    // а не сворачивает приложение. Вложенные экраны вкладки (товар, заказ…) закрываются как обычно —
    // до этой проверки «назад» доходит только когда в ветке больше нечего закрывать.
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onTap(0);
      },
      child: Scaffold(
        extendBody: true,
        body: RepaintBoundary(child: shell),
        bottomNavigationBar: RepaintBoundary(
          child: AppBottomNav(currentIndex: shell.currentIndex, onTap: _onTap),
        ),
      ),
    );
  }
}

/// Плавающая нижняя навигация Liquid Glass (в стиле Payk): 3D-иконки, подписи и счётчики.
class AppBottomNav extends ConsumerWidget {
  const AppBottomNav({super.key, required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartCountProvider);
    final chatUnread = ref.watch(chatUnreadCountProvider);
    return LiquidGlassBottomBar(
      currentIndex: currentIndex,
      onTap: onTap,
      items: [
        for (var i = 0; i < _tabs.length; i++)
          _navItem(context, _tabs[i], i == _chatTabIndex ? chatUnread : (i == _cartTabIndex ? cartCount : 0)),
      ],
    );
  }

  LiquidGlassNavItem _navItem(BuildContext context, _Tab tab, int badge) {
    final label = context.t(tab.labelKey);
    final semanticLabel = badge > 0 && tab.labelKey == 'app.nav.cart'
        ? context.t('nav.cartCount', {'count': badge})
        : (badge > 0 && tab.labelKey == 'app.nav.chat' ? context.t('nav.chatUnread', {'count': badge}) : label);
    return LiquidGlassNavItem(
      icon: tab.icon,
      label: label,
      badgeCount: badge,
      semanticLabel: semanticLabel,
    );
  }
}

/// Контейнер вкладок: как IndexedStack (состояние вкладок живёт), но новая вкладка мягко
/// проявляется (180 мс) вместо резкой подмены. Неактивные вкладки — offstage и без тикеров.
class FadeBranches extends StatefulWidget {
  const FadeBranches({super.key, required this.currentIndex, required this.children});

  final int currentIndex;
  final List<Widget> children;

  @override
  State<FadeBranches> createState() => _FadeBranchesState();
}

class _FadeBranchesState extends State<FadeBranches> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(FadeBranches old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) {
      if (MediaQuery.of(context).disableAnimations) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Offstage(
            offstage: i != widget.currentIndex,
            child: TickerMode(
              enabled: i == widget.currentIndex,
              // Обёртка одинаковая для всех вкладок — дерево не меняется, состояние не теряется.
              child: FadeTransition(opacity: i == widget.currentIndex ? _fade : kAlwaysCompleteAnimation, child: widget.children[i]),
            ),
          ),
      ],
    );
  }
}
