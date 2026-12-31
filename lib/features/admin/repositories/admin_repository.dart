import '../../../models/platform_news_item.dart';
import '../../workshop/models/workshop_models.dart';
import '../models/admin_models.dart';

class AdminAuthResult {
  const AdminAuthResult({this.account, this.error});

  final AdminAccount? account;
  final String? error;

  bool get isSuccess => account != null && error == null;
}

class AdminPermissionException implements Exception {
  const AdminPermissionException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AdminReviewItem {
  const AdminReviewItem({
    required this.review,
    required this.workshopName,
  });

  final WorkshopReview review;
  final String workshopName;
}

class AdminServiceRecordItem {
  const AdminServiceRecordItem({
    required this.record,
    required this.workshopName,
  });

  final WorkshopServiceRecord record;
  final String workshopName;
}

/// Abstract contract for the Super Admin backend.
/// Implement this with Supabase later without changing any admin UI screen.
abstract class AdminRepository {
  Future<AdminAccount?> restoreSession();
  Future<AdminAuthResult> login({
    required String username,
    required String password,
  });
  Future<void> logout();

  Future<List<AdminAccount>> loadAdminAccounts();
  Future<void> upsertAdminAccount({
    required AdminAccount account,
    String? plainPassword,
    required AdminAccount actor,
  });
  Future<void> toggleAdminActive({
    required String adminId,
    required bool isActive,
    required AdminAccount actor,
  });

  Future<AdminOverviewStats> loadOverviewStats();

  Future<List<AdminWorkshopSummary>> loadWorkshops();

  /// Fleets (rental offices, companies) with their vehicle count.
  Future<List<AdminFleetSummary>> loadFleets();

  /// A suspended fleet keeps its data but adds no vehicles or expenses.
  Future<void> setFleetActive({
    required String fleetId,
    required bool isActive,
    required AdminAccount actor,
  });
  Future<void> setWorkshopCertified({
    required String workshopId,
    required bool isCertified,
    required AdminAccount actor,
  });
  Future<void> saveWorkshopProfile({
    required WorkshopProfile profile,
    required AdminAccount actor,
  });
  Future<void> toggleLoyaltyRuleActive({
    required String workshopId,
    required String ruleId,
    required bool isActive,
    required AdminAccount actor,
  });

  Future<List<AdminUserSummary>> loadUsers();
  Future<void> setUserSuspended({
    required String accountId,
    required bool suspended,
    required AdminAccount actor,
  });
  Future<void> deleteUser({
    required String accountId,
    required AdminAccount actor,
  });

  /// Sets a temporary password for someone who forgot theirs (they call
  /// the admin; accounts have no real email). Ends their open sessions.
  Future<void> setTemporaryPassword({
    required String accountId,
    required String password,
    required AdminAccount actor,
  });

  Future<List<SubscriptionPlan>> loadPlans();
  Future<void> savePlan({
    required SubscriptionPlan plan,
    required AdminAccount actor,
  });
  Future<void> deletePlan({
    required String planId,
    required AdminAccount actor,
  });

  Future<List<WorkshopSubscription>> loadWorkshopSubscriptions();
  Future<WorkshopSubscription> assignOrRenewSubscription({
    required String workshopId,
    required SubscriptionPlan plan,
    required AdminAccount actor,
    double? customPriceLyd,
    int? customDays,
    String notes = '',
    String paymentMethod = 'cash',
    DateTime? paidOn,
  });
  Future<void> setSubscriptionSuspended({
    required String workshopId,
    required bool suspended,
    required AdminAccount actor,
  });

  Future<List<PlatformNewsItem>> loadAllNews();
  Future<void> saveNews({
    required PlatformNewsItem item,
    required AdminAccount actor,
  });
  Future<void> deleteNews({
    required String newsId,
    required AdminAccount actor,
  });

  Future<List<AdminServiceRecordItem>> loadAllServiceRecords();
  Future<List<AdminReviewItem>> loadAllReviews();
  Future<void> deleteReview({
    required String workshopId,
    required String reviewId,
    required AdminAccount actor,
  });

  Future<PlatformSettings> loadPlatformSettings();
  Future<void> savePlatformSettings({
    required PlatformSettings settings,
    required AdminAccount actor,
  });

  Future<List<AdminAuditLog>> loadAuditLogs();
}
