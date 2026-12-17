import '../features/rider/screens/route_group_map_screen.dart';
import 'package:go_router/go_router.dart';
import '../core/storage/auth_storage.dart';
import '../core/services/route_tracking_manager.dart';
import '../features/auth/screens/splash_screen.dart';
import '../features/auth/screens/update_required_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/auth/screens/onboarding_screen.dart';
import '../features/auth/screens/select_role_screen.dart';
import '../features/admin/screens/moderation_home_screen.dart';
import '../features/admin/screens/moderation_comments_screen.dart';
import '../features/admin/screens/moderation_routes_screen.dart';
import '../features/admin/screens/similar_routes_screen.dart';
import '../features/admin/screens/moderation_catalog_comments_screen.dart';
import '../features/admin/screens/moderation_blocked_users_screen.dart';
import '../features/admin/screens/moderation_public_routes_screen.dart';
import '../features/admin/screens/moderation_reports_screen.dart';
import '../features/legal/legal_screen.dart';
import '../features/legal/consent_screen.dart';
import '../features/rider/screens/account_screen.dart';
import '../features/rider/screens/catalog_screen.dart';
import '../features/rider/screens/catalog_detail_screen.dart';
import '../features/rider/screens/catalog_plan_screen.dart';
import '../features/auth/screens/forgot_password_screen.dart';
import '../features/auth/screens/reset_password_screen.dart';
import '../features/rider/screens/rider_home_screen.dart';
import '../features/rider/screens/rider_profile_screen.dart';
import '../features/rider/screens/rider_edit_profile_screen.dart';
import '../features/rider/screens/rider_motos_screen.dart';
import '../features/rider/screens/rider_moto_form_screen.dart';
import '../features/rider/screens/create_route_screen.dart';
import '../features/rider/screens/route_assistant_screen.dart';
import '../features/rider/screens/route_generator_screen.dart';
import '../features/rider/screens/route_import_screen.dart';
import '../features/rider/screens/route_import_gpx_screen.dart';
import '../features/rider/screens/route_result_screen.dart';
import '../features/rider/screens/friends_screen.dart';
import '../features/rider/screens/friends_search_screen.dart';
import '../features/rider/screens/my_routes_screen.dart';
import '../features/rider/screens/route_tracking_screen.dart';
import '../features/rider/screens/route_summary_screen.dart';
import '../features/rider/screens/achievements_screen.dart';
import '../features/rider/screens/achievement_celebration_screen.dart';
import '../features/rider/screens/route_detail_screen.dart';
import '../features/rider/screens/notifications_screen.dart';
import '../features/rider/screens/expenses_screen.dart';
import '../features/rider/screens/expense_form_screen.dart';
import '../features/auth/screens/verify_email_screen.dart';

final router = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/update-required',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return UpdateRequiredScreen(storeUrl: '${extra?['store_url'] ?? ''}');
      },
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return ResetPasswordScreen(email: extra?['email'] ?? '');
      },
    ),
    GoRoute(
      path: '/admin/moderation',
      builder: (context, state) => const ModerationHomeScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/comments',
      builder: (context, state) => const ModerationCommentsScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/routes',
      builder: (context, state) => const ModerationRoutesScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/routes/:id/similar',
      builder: (context, state) => SimilarRoutesScreen(
        routeId: int.parse(state.pathParameters['id']!),
        title: '${(state.extra as Map<String, dynamic>?)?['title'] ?? ''}',
      ),
    ),
    GoRoute(
      path: '/admin/moderation/reports',
      builder: (context, state) => const ModerationReportsScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/reports/:id',
      builder: (context, state) =>
          ModerationReportDetailScreen(reportId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/admin/moderation/public-routes',
      builder: (context, state) => const ModerationPublicRoutesScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/blocked-users',
      builder: (context, state) => const ModerationBlockedUsersScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/public-routes/:id',
      builder: (context, state) =>
          ModerationPublicRouteDetailScreen(routeId: int.parse(state.pathParameters['id']!)),
    ),
    // Terminos y politica de privacidad: publicas (se leen antes de registrarse).
    GoRoute(
      path: '/consent',
      builder: (context, state) => ConsentScreen(next: state.uri.queryParameters['next'] ?? '/rider/home'),
    ),
    GoRoute(
      path: '/legal/:doc',
      builder: (context, state) => LegalScreen(doc: state.pathParameters['doc'] ?? 'terms'),
    ),
    GoRoute(
      path: '/rider/account',
      builder: (context, state) => const AccountScreen(),
    ),
    GoRoute(
      path: '/admin/moderation/catalog-comments',
      builder: (context, state) => const ModerationCatalogCommentsScreen(),
    ),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/verify-email',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>;
        return VerifyEmailScreen(email: extra['email']);
      },
    ),
    GoRoute(
      path: '/select-role',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>;
        return SelectRoleScreen(
          userId: extra['user_id'],
          roles:  List<String>.from(extra['roles']),
          password: extra['password'] ?? '',
          selectionToken: extra['selection_token'],
        );
      },
    ),
    GoRoute(
      path: '/rider/home',
      builder: (context, state) => const RiderHomeScreen(),
    ),
    GoRoute(
      path: '/rider/profile',
      builder: (context, state) => const RiderProfileScreen(),
    ),
    GoRoute(
      path: '/rider/edit-profile',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>;
        return RiderEditProfileScreen(profile: extra);
      },
    ),
    GoRoute(
      path: '/rider/motos',
      builder: (context, state) => const RiderMotosScreen(),
    ),
    GoRoute(
      path: '/rider/motos/add',
      builder: (context, state) => const RiderMotoFormScreen(),
    ),
    GoRoute(
      path: '/rider/motos/edit',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>;
        return RiderMotoFormScreen(moto: extra);
      },
    ),
    GoRoute(
      path: '/rider/my-routes',
      builder: (context, state) => const MyRoutesScreen(),
    ),
    GoRoute(
      path: '/rider/tracking',
      builder: (context, state) {
        // Si se llega sin datos —un enlace directo a esta ruta, o un arranque
        // de la app sobre esta pantalla— se usa el tracking guardado en el
        // gestor. El `as Map<String, dynamic>` a secas reventaba con null.
        final extra = state.extra;
        final tracking = extra is Map<String, dynamic>
            ? extra
            : RouteTrackingManager.instance.data;

        // Y si tampoco hay nada guardado, no hay ruta que enseñar.
        if (tracking == null) return const RiderHomeScreen();

        return RouteTrackingScreen(tracking: tracking);
      },
    ),
    GoRoute(
      path: '/rider/tracking/group',
      builder: (context, state) {
        final e = state.extra;
        if (e is! Map<String, dynamic>) return const RiderHomeScreen();
        return RouteGroupMapScreen(routeId: e['route_id'] as int, title: (e['title'] ?? '').toString());
      },
    ),
    GoRoute(
      path: '/rider/summary',
      builder: (context, state) {
        final tracking = state.extra as Map<String, dynamic>;
        return RouteSummaryScreen(
          tracking: tracking,
          fromHistory: tracking['from_history'] == true,
        );
      },
    ),
    GoRoute(
      path: '/rider/achievements',
      builder: (context, state) => const AchievementsScreen(),
    ),
    GoRoute(
      path: '/rider/celebration',
      builder: (context, state) {
        // extra puede ser la lista de logros, o un mapa con la lista y la
        // ruta de destino al cerrar.
        final extra = state.extra;
        if (extra is Map<String, dynamic>) {
          return AchievementCelebrationScreen(
            achievements: List<Map<String, dynamic>>.from(extra['achievements'] as List),
            nextRoute: extra['next'] as String? ?? '/rider/home',
          );
        }
        return AchievementCelebrationScreen(
          achievements: List<Map<String, dynamic>>.from(extra as List),
        );
      },
    ),
    GoRoute(
      path: '/rider/routes/:id',
      builder: (context, state) {
        final id = int.parse(state.pathParameters['id']!);
        return RouteDetailScreen(routeId: id);
      },
    ),
    GoRoute(
      path: '/rider/routes/:id/expenses',
      builder: (context, state) => ExpensesScreen(routeId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/rider/expense-groups/:id',
      builder: (context, state) => ExpensesScreen(groupId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/rider/expense-form',
      builder: (context, state) {
        final x = state.extra as Map<String, dynamic>;
        return ExpenseFormScreen(group: Map<String, dynamic>.from(x['group']), expense: x['expense'] == null ? null : Map<String, dynamic>.from(x['expense']));
      },
    ),
    GoRoute(
      path: '/rider/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/rider/friends',
      builder: (context, state) => FriendsScreen(
        initialTab: (state.extra is Map ? (state.extra as Map)['tab'] as int? : null) ?? 0,
      ),
    ),
    GoRoute(
      path: '/rider/friends/search',
      builder: (context, state) => const FriendsSearchScreen(),
    ),
    GoRoute(
      path: '/rider/create-route',
      builder: (context, state) => const CreateRouteScreen(),
    ),
    // Asistente: una frase en vez de un formulario de veintitantos campos.
    GoRoute(
      path: '/rider/route-assistant',
      builder: (context, state) => const RouteAssistantScreen(),
    ),
    GoRoute(
      path: '/rider/route-generator',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return RouteGeneratorScreen(initialData: extra);
      },
    ),
    GoRoute(
      path: '/rider/route-import',
      builder: (context, state) => const RouteImportScreen(),
    ),
    GoRoute(
      path: '/rider/route-import-gpx',
      builder: (context, state) => const RouteImportGpxScreen(),
    ),
    GoRoute(
      path: '/rider/route-result',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>;
        return RouteResultScreen(result: extra);
      },
    ),
    // Rutas moteras: el catálogo de rutas comprobadas y las que publican los moteros.
    GoRoute(
      path: '/rider/catalog',
      builder: (context, state) => const CatalogScreen(),
    ),
    GoRoute(
      path: '/rider/catalog/:id',
      builder: (context, state) =>
          CatalogDetailScreen(id: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/rider/catalog/:id/plan',
      builder: (context, state) => CatalogPlanScreen(
        id: int.parse(state.pathParameters['id']!),
        route: (state.extra as Map<String, dynamic>?) ?? const {},
      ),
    ),
  ],
  redirect: (context, state) async {
    final isLoggedIn = await AuthStorage.isLoggedIn();
    final isSplash   = state.matchedLocation == '/splash';
    final isAuth     = state.matchedLocation == '/login' ||
                       state.matchedLocation == '/register' ||
                       state.matchedLocation == '/verify-email' ||
                       state.matchedLocation == '/update-required' ||
                       state.matchedLocation == '/select-role' ||
                       state.matchedLocation == '/forgot-password' ||
                       state.matchedLocation.startsWith('/legal/') ||
                       state.matchedLocation.startsWith('/reset-password');

    if (!isLoggedIn && !isAuth && !isSplash) return '/login';
    return null;
  },
);