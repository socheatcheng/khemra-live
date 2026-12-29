import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../controllers/ai_live_controller.dart';
import '../controllers/auth_controller.dart';
import '../models/ai_live_models.dart';
import '../screens/deep_link_destination_screen.dart';
import 'debug_log_store.dart';

/// Metadata for an allowlisted Khemra `khemra://` deep-link route (§4).
class KhemraDeepLinkSpec {
  const KhemraDeepLinkSpec({
    required this.uri,
    required this.titleEn,
    required this.titleKh,
    required this.descriptionEn,
    required this.descriptionKh,
    required this.audienceEn,
    required this.audienceKh,
    required this.icon,
    required this.requiresSellerShop,
    required this.stepsEn,
    required this.stepsKh,
  });

  final String uri;
  final String titleEn;
  final String titleKh;
  final String descriptionEn;
  final String descriptionKh;
  final String audienceEn;
  final String audienceKh;
  final IconData icon;
  final bool requiresSellerShop;
  final List<String> stepsEn;
  final List<String> stepsKh;
}

/// Observes app navigation so the app-level Floating AI Live Mini-Bar knows
/// when the user has navigated away from the AI Live root screen (e.g., via
/// voice RPC `open_deep_link`) or opened the fullscreen Guide WebView.
class AiLiveRouteObserver extends NavigatorObserver with ChangeNotifier {
  final List<Route<dynamic>> _stack = [];
  bool _disposed = false;
  bool _notifyScheduled = false;

  bool get isAtRoot => _stack.length <= 1;
  String? get currentRouteName =>
      _stack.isEmpty ? null : _stack.last.settings.name;
  bool get isGuideViewerOpen =>
      currentRouteName == KhemraDeepLinkRouter.guideViewerRouteName;

  void _scheduleNotify() {
    if (_disposed || _notifyScheduled) return;
    _notifyScheduled = true;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      Future<void>.microtask(() {
        _notifyScheduled = false;
        if (!_disposed) {
          notifyListeners();
        }
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _stack.add(route);
    _scheduleNotify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _stack.remove(route);
    _scheduleNotify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _stack.remove(route);
    _scheduleNotify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute != null) {
      final idx = _stack.indexOf(oldRoute);
      if (idx != -1) {
        if (newRoute != null) {
          _stack[idx] = newRoute;
        } else {
          _stack.removeAt(idx);
        }
        _scheduleNotify();
        return;
      }
    }
    if (newRoute != null) {
      _stack.add(newRoute);
    }
    _scheduleNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Strict allowlisted router for voice-triggered (`open_deep_link` RPC) and
/// guide-card deep links (§4). Never forwards URIs blindly to OS intent APIs.
class KhemraDeepLinkRouter {
  KhemraDeepLinkRouter({
    required this.navigatorKey,
    required this.routeObserver,
    required this.authController,
    required this.liveController,
    required this.debugLog,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final AiLiveRouteObserver routeObserver;
  final AuthController authController;
  final AiLiveController liveController;
  final DebugLogStore debugLog;

  static const String deepLinkRoutePrefix = '/deep-link/';
  static const String guideViewerRouteName = '/guide-viewer';

  static String routeNameFor(String deepLinkUri) {
    final parsed = Uri.tryParse(deepLinkUri.trim());
    if (parsed == null) return deepLinkRoutePrefix;
    final host = parsed.host;
    final path = parsed.path;
    return '$deepLinkRoutePrefix$host$path';
  }

  /// Strict client-side allowlist matching Section 4 of
  /// `ai-live-knowledge-integration.md`.
  static const Map<String, KhemraDeepLinkSpec> _routeSpecs = {
    'khemra://my-busines/register': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/register',
      titleEn: 'Register Seller Store',
      titleKh: 'ចុះឈ្មោះគណនី និងបង្កើតហាង',
      descriptionEn:
          'Account registration and seller store setup in Khemra Nexus.',
      descriptionKh: 'ការចុះឈ្មោះគណនី និងការបង្កើតហាងលក់ទំនិញក្នុង Khemra Nexus។',
      audienceEn: 'Seller (New)',
      audienceKh: 'អ្នកលក់ (ថ្មី)',
      icon: Icons.store_mall_directory_outlined,
      requiresSellerShop: false,
      stepsEn: [
        'Enter shop name, business category, and contact details.',
        'Verify your merchant profile and payout settings.',
        'Publish your store to start adding products.',
      ],
      stepsKh: [
        'បញ្ចូលឈ្មោះហាង ប្រភេទអាជីវកម្ម និងព័ត៌មានទំនាក់ទំនង។',
        'ផ្ទៀងផ្ទាត់ព័ត៌មានអ្នកលក់ និងការកំណត់ការទូទាត់។',
        'បើកដំណើរការហាងរបស់អ្នក ដើម្បីចាប់ផ្ដើមបន្ថែមផលិតផល។',
      ],
    ),
    'khemra://my-busines/add-item': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/add-item',
      titleEn: 'Add Product',
      titleKh: 'បន្ថែមផលិតផលថ្មី',
      descriptionEn:
          'Create products, configure retail & wholesale pricing, and publish to your catalog.',
      descriptionKh:
          'បង្កើតផលិតផល កំណត់តម្លៃលក់រាយ និងលក់ដុំ ព្រមទាំងផ្សព្វផ្សាយក្នុងបញ្ជីទំនិញ។',
      audienceEn: 'Seller',
      audienceKh: 'អ្នកលក់',
      icon: Icons.add_box_outlined,
      requiresSellerShop: true,
      stepsEn: [
        'Add product photos, name, SKU, and category.',
        'Configure retail and wholesale pricing tiers.',
        'Set opening stock quantity and publish to catalog.',
      ],
      stepsKh: [
        'បន្ថែមរូបភាពផលិតផល ឈ្មោះ លេខកូដ SKU និងប្រភេទទំនិញ។',
        'កំណត់តម្លៃលក់រាយ និងតម្លៃលក់ដុំ។',
        'កំណត់ចំនួនស្តុកដំបូង ហើយរក្សាទុកដើម្បីបង្ហាញក្នុងហាង។',
      ],
    ),
    'khemra://my-busines/create-invoice': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/create-invoice',
      titleEn: 'Create Sale Contract / Invoice',
      titleKh: 'បង្កើតវិក្កយបត្រ និងកិច្ចសន្យាលក់',
      descriptionEn:
          'Add a buyer, select catalog items, and issue a sale contract or invoice.',
      descriptionKh:
          'ជ្រើសរើសអ្នកទិញ បន្ថែមទំនិញ និងបង្កើតកិច្ចសន្យាលក់ ឬវិក្កយបត្រ។',
      audienceEn: 'Seller',
      audienceKh: 'អ្នកលក់',
      icon: Icons.receipt_long_outlined,
      requiresSellerShop: true,
      stepsEn: [
        'Select an existing buyer or register a new buyer.',
        'Add items, quantities, and installment terms if applicable.',
        'Review totals and send the contract for buyer acceptance.',
      ],
      stepsKh: [
        'ជ្រើសរើសអ្នកទិញដែលមានស្រាប់ ឬបន្ថែមអ្នកទិញថ្មី។',
        'បន្ថែមទំនិញ បរិមាណ និងលក្ខខណ្ឌបង់រំលស់ប្រសិនបើមាន។',
        'ពិនិត្យសរុបទឹកប្រាក់ រួចផ្ញើកិច្ចសន្យាឱ្យអ្នកទិញយល់ព្រម។',
      ],
    ),
    'khemra://my-busines/check-sell-history': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/check-sell-history',
      titleEn: 'Sales History & Contracts',
      titleKh: 'ប្រវត្តិការលក់ និងកិច្ចសន្យា',
      descriptionEn:
          'Inspect active sale contracts, completed sales, and receipts.',
      descriptionKh:
          'ពិនិត្យកិច្ចសន្យាលក់ ការលក់ដែលបានបញ្ចប់ និងវិក្កយបត្ររបស់ហាង។',
      audienceEn: 'Seller',
      audienceKh: 'អ្នកលក់',
      icon: Icons.history_edu_outlined,
      requiresSellerShop: true,
      stepsEn: [
        'Filter contracts by Pending, Active, or Completed status.',
        'Review line items, delivery updates, and payment status.',
        'Open or share receipts with your buyer.',
      ],
      stepsKh: [
        'ត្រងកិច្ចសន្យាតាមស្ថានភាព រង់ចាំ កំពុងដំណើរការ ឬបានបញ្ចប់។',
        'ពិនិត្យបញ្ជីទំនិញ ការដឹកជញ្ជូន និងស្ថានភាពការទូទាត់។',
        'បើក ឬចែករំលែកវិក្កយបត្រទៅកាន់អ្នកទិញ។',
      ],
    ),
    'khemra://my-busines/buyer-contract-acceptance': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/buyer-contract-acceptance',
      titleEn: 'Buyer Contract Acceptance',
      titleKh: 'ការយល់ព្រមកិច្ចសន្យាអ្នកទិញ',
      descriptionEn:
          'Review pending purchase contracts, confirm acceptance, and track delivery.',
      descriptionKh:
          'ពិនិត្យកិច្ចសន្យាទិញដែលរង់ចាំ យល់ព្រមទទួល និងតាមដានការដឹកជញ្ជូន។',
      audienceEn: 'Buyer',
      audienceKh: 'អ្នកទិញ',
      icon: Icons.assignment_turned_in_outlined,
      requiresSellerShop: false,
      stepsEn: [
        'Review contract terms, prices, and payment schedule.',
        'Confirm contract acceptance to activate the order.',
        'Track delivery progress until receipt confirmation.',
      ],
      stepsKh: [
        'ពិនិត្យលក្ខខណ្ឌកិច្ចសន្យា តម្លៃ និងកាលវិភាគបង់ប្រាក់។',
        'ចុចយល់ព្រមកិច្ចសន្យា ដើម្បីចាប់ផ្ដើមការបញ្ជាទិញ។',
        'តាមដានការដឹកជញ្ជូនរហូតដល់ទទួលទំនិញ។',
      ],
    ),
    'khemra://my-busines/repay-installment': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/repay-installment',
      titleEn: 'Repay Installment',
      titleKh: 'បង់ប្រាក់រំលស់',
      descriptionEn:
          'View upcoming installment dues and submit repayments as a buyer.',
      descriptionKh: 'ពិនិត្យកាលវិភាគបង់រំលស់ដែលជិតដល់កំណត់ និងធ្វើការបង់ប្រាក់។',
      audienceEn: 'Buyer',
      audienceKh: 'អ្នកទិញ',
      icon: Icons.payments_outlined,
      requiresSellerShop: false,
      stepsEn: [
        'Choose the active contract and due installment.',
        'Submit your repayment and upload transfer proof if required.',
        'Receive confirmation once the seller verifies payment.',
      ],
      stepsKh: [
        'ជ្រើសរើសកិច្ចសន្យា និងវគ្គបង់រំលស់ដែលដល់កំណត់។',
        'ធ្វើការបង់ប្រាក់ និងបញ្ចូលភស្តុតាងផ្ទេរប្រាក់ប្រសិនបើត្រូវការ។',
        'ទទួលបានការបញ្ជាក់ នៅពេលអ្នកលក់ផ្ទៀងផ្ទាត់ការទូទាត់រួច។',
      ],
    ),
    'khemra://my-busines/collect-payment': KhemraDeepLinkSpec(
      uri: 'khemra://my-busines/collect-payment',
      titleEn: 'Collect Payment & Installments',
      titleKh: 'តាមដាន និងប្រមូលប្រាក់រំលស់',
      descriptionEn:
          'Monitor buyer installment schedules and confirm received payments.',
      descriptionKh:
          'តាមដានកាលវិភាគបង់រំលស់របស់អ្នកទិញ និងបញ្ជាក់ការទទួលប្រាក់។',
      audienceEn: 'Seller',
      audienceKh: 'អ្នកលក់',
      icon: Icons.account_balance_wallet_outlined,
      requiresSellerShop: true,
      stepsEn: [
        'Review upcoming and overdue buyer installments.',
        'Inspect submitted payment proofs from buyers.',
        'Confirm received payment to update the contract balance.',
      ],
      stepsKh: [
        'ពិនិត្យបញ្ជីបង់រំលស់ដែលជិតដល់កំណត់ ឬហួសកំណត់។',
        'ផ្ទៀងផ្ទាត់ភស្តុតាងបង់ប្រាក់ពីអ្នកទិញ។',
        'ចុចបញ្ជាក់ការទទួលប្រាក់ ដើម្បីធ្វើបច្ចុប្បន្នភាពសមតុល្យ។',
      ],
    ),
  };

  static const Set<String> _authorizedSellerRoles = {
    'SHOP_OWNER',
    'ADMIN',
    'OWNER',
    'SELLER',
    'MANAGER',
    'STAFF',
  };

  static Set<String> get allowedRoutes => Set.unmodifiable(_routeSpecs.keys);

  static KhemraDeepLinkSpec? specFor(String rawDeepLink) {
    return _routeSpecs[rawDeepLink.trim()];
  }

  static bool isAllowed(String rawDeepLink) {
    return _routeSpecs.containsKey(rawDeepLink.trim());
  }

  /// Evaluates strict allowlist + auth + seller/role guards (§4).
  static DeepLinkRpcResult validateRoute(
    String rawDeepLink, {
    required bool isAuthenticated,
    required bool hasKnownShopContext,
    required List<AiLiveShop> shops,
  }) {
    final trimmed = rawDeepLink.trim();
    final spec = _routeSpecs[trimmed];
    if (spec == null) {
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonUnsupportedRoute,
      );
    }

    if (!isAuthenticated) {
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonPermissionDenied,
      );
    }

    if (spec.requiresSellerShop) {
      if (hasKnownShopContext && shops.isEmpty) {
        return const DeepLinkRpcResult.failure(
          DeepLinkRpcResult.reasonSellerRequired,
        );
      }
      if (shops.isNotEmpty) {
        final hasSellerRole = shops.any((shop) {
          final role = shop.role.trim().toUpperCase();
          return role.isEmpty || _authorizedSellerRoles.contains(role);
        });
        if (!hasSellerRole) {
          return const DeepLinkRpcResult.failure(
            DeepLinkRpcResult.reasonPermissionDenied,
          );
        }
      }
    }

    return const DeepLinkRpcResult.success();
  }

  /// Opens an allowlisted `khemra://` screen while keeping the LiveKit Room
  /// alive (minimizing AI Live into the floating mini-bar).
  Future<DeepLinkRpcResult> openFromAiLive(
    DeepLinkRpcRequest request, {
    bool triggeredByVoiceRpc = true,
  }) async {
    final validation = validateRoute(
      request.deepLink,
      isAuthenticated: authController.isAuthenticated,
      hasKnownShopContext: liveController.hasKnownShopContext,
      shops: liveController.currentShops,
    );
    if (!validation.ok) {
      debugLog.error(
        'Deep-link refused (${validation.reason})',
        detail: request.deepLink,
      );
      return validation;
    }

    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      debugLog.error(
        'Deep-link refused (not_available): navigator not mounted',
        detail: request.deepLink,
      );
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonNotAvailable,
      );
    }

    final spec = _routeSpecs[request.deepLink.trim()]!;
    final routeName = routeNameFor(spec.uri);
    final route = MaterialPageRoute<void>(
      settings: RouteSettings(name: routeName),
      builder: (_) => DeepLinkDestinationScreen(
        spec: spec,
        languageCode: authController.languageCode,
        liveController: liveController,
        requestedTitle: request.title,
        segmentId: request.segmentId,
        triggeredByVoiceRpc: triggeredByVoiceRpc,
      ),
    );

    final currentName = routeObserver.currentRouteName;
    if (currentName != null && currentName.startsWith(deepLinkRoutePrefix)) {
      navigator.pushReplacement(route);
    } else {
      navigator.push(route);
    }

    debugLog.info(
      triggeredByVoiceRpc
          ? 'Opened deep-link via voice RPC'
          : 'Opened deep-link from guide card',
      detail: spec.uri,
    );
    return const DeepLinkRpcResult.success();
  }

  void returnToAiLive() {
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }
}
