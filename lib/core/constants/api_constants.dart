
class ApiConstants {
  static const String baseUrl = 'https://api.acczite.in'; // Or whatever baseUrl is correct
  static const String imageBaseUrl = 'https://api.acczite.in';

  // Nutra Auth endpoints
  static const String lookup = '/api/user/lookup';
  static const String signin = '/api/user/signin';
  static const String logout = '/api/user/logout';
  static const String forgotPassword = '/api/auth/forgot-password';
  static const String resetPassword = '/api/auth/reset-password';
  static const String resendVerification = '/api/auth/resend-verification';
  
  // Dynamic auth me endpoint: /api/auth/me/${role}
  static String me(String role) => '/api/auth/me/$role';

  // Nutra Admin endpoints
  static const String nutraAdminDashboard = '/api/nutra/admin/dashboard';
  static const String nutraAdminMembers = '/api/nutra/admin/members';
  static const String nutraMembers = nutraAdminMembers;
  
  // Enquiry endpoints
  static const String gymInquiries = '/api/gym/inquiry';
  static const String gymInquiryStats = '/api/gym/inquiry/stats/dashboard';
  static String gymInquiryUpdate(String id) => '/api/gym/inquiry/$id';
  static String deleteGymInquiry(String id) => '/api/gym/inquiry/$id';
  static String convertGymInquiry(String id) => '/api/gym/inquiry/$id/convert-to-member';
  static String gymInquiryScheduleAppointment(String id) => '/api/gym/inquiry/$id/schedule-appointment';
  static const String gymStaff = '/api/gym/staff';

  // Nutra specific helpers for conversions
  static const String nutraMembershipPlans = '/api/nutra/admin/membership-plans';
  static String nutraMembershipPlanUpdate(String id) => '/api/nutra/admin/membership-plans/$id';
  static String nutraMembershipPlanDelete(String id) => '/api/nutra/admin/membership-plans/$id';
  static String nutraMembershipPlanToggle(String id) => '/api/nutra/admin/membership-plans/$id/toggle';
  static const String nutraTrainers = '/api/nutra/admin/trainers';
  static const String nutraPlanGoals = '/api/nutra/admin/plan-goals';
  static String nutraMemberDetail(String id) => '/api/nutra/members/$id';
  static String nutraMemberUpdate(String id) => '/api/nutra/admin/members/$id';
  static String nutraMemberDelete(String id) => '/api/nutra/admin/members/$id';
  static String nutraCheckMobile(String mobile) => '/api/nutra/admin/members/check-mobile/$mobile';
  static String nutraAdminMemberBodyComposition(String id) => '/api/nutra/admin/members/$id/body-composition';
  static String nutraAdminMemberProgress(String id) => '/api/nutra/admin/members/$id/progress';
  static String nutraReceiptByPaymentHistory(String historyId) => '/api/nutra/receipt/payment/$historyId';
  static String nutraReceiptByMember(String memberId) => '/api/nutra/receipt/member/$memberId';
  static String nutraPublicReceiptByPaymentId(String paymentId) => '/api/public/nutra/receipt/payment/$paymentId';
  static String nutraPublicReceiptByMemberId(String memberId) => '/api/public/nutra/receipt/member/$memberId';
  
  // Nutra Consultation endpoints
  static const String nutraConsultationsAll = '/api/nutra/member/consultation/all';
  static String nutraConsultationView(String id) => '/api/nutra/member/consultation/$id';

  // Nutra Renewal Requests
  static const String nutraRenewalPending = '/api/nutra/renewal/pending';
  static const String nutraRenewalHistory = '/api/nutra/renewal/history';
  static String nutraRenewalApprove(String id) => '/api/nutra/renewal/$id/approve';
  static String nutraRenewalReject(String id) => '/api/nutra/renewal/$id/reject';

  // Nutra Staff Management
  static const String nutraReceptionists = '/api/nutra/admin/receptionists';
  static String nutraReceptionistUpdate(String id) => '/api/nutra/admin/receptionists/$id';
  static String nutraReceptionistDelete(String id) => '/api/nutra/admin/receptionists/$id';
  
  static String nutraTrainerUpdate(String id) => '/api/nutra/admin/trainers/$id';
  static String nutraTrainerDelete(String id) => '/api/nutra/admin/trainers/$id';
  static String nutraTrainerProfile(String id) => '/api/nutra/admin/trainers/$id/profile';

  // Nutra Trainer specific endpoints
  static const String nutraTrainerDashboard = '/api/nutra/trainer/dashboard';
  static const String nutraStaffAttendanceStatus = '/api/nutra/staff/attendance-status';
  static String nutraStaffCheckIn(String orgId) => '/api/nutra/staff/check-in?orgId=$orgId';
  static const String nutraStaffCheckOut = '/api/nutra/staff/check-out';
  static const String nutraAdminSessions = '/api/nutra/admin/sessions';
  static String nutraTrainerSessionList(String id) => '/api/nutra/session/list/$id';
  static String nutraTrainerSessionDelete(String id) => '/api/nutra/session/delete/$id';
  static String nutraSessionUpdate(String id) => '/api/nutra/session/update/$id';
  static const String nutraTrainerSessionJoin = '/api/nutra/session/join';
  static const String nutraTrainerClients = '/api/nutra/trainer/clients';
  static String nutraClientProfileById(String id) => '/api/nutra/members/$id';
  static String gymMemberTemplates(String memberId) => '/api/gym/templates?memberId=$memberId';
  static String nutraConsultationGet(String userId) => '/api/nutra/member/consultation/$userId';
  static const String nutraConsultationSave = '/api/nutra/member/consultation';
  static const String nutraTrainerAvailability = '/api/nutra/trainer/availability';
  static const String nutraTrainerMyProfile = '/api/nutra/trainer/profile';
  static String nutraTrainerBodyComposition(String id) => '/api/nutra/trainer/members/$id/body-composition';
  static const String nutraTrainerMarketingTransformations = '/api/nutra/trainer/marketing/transformations';
  static String nutraDeleteTransformation(String id) => '/api/nutra/admin/marketing/transformations/$id';

  // Nutra Attendance Reports
  static const String nutraAttendanceReports = '/api/nutra/admin/reports/attendance';

  // Workout Plan Builder
  static const String workoutTemplates = '/api/gym/templates';
  static String workoutTemplateDetails(String id) => '/api/gym/templates/$id';
  static String workoutTemplateAssign(String id) => '/api/gym/templates/$id/assign';
  static const String gymExercises = '/api/gym/exercises';
  static const String fileUpload = '/api/files';

  // Nutra Member endpoints
  static const String nutraMemberDashboard = '/api/nutra/member/dashboard';
  static const String nutraMemberProfile = '/api/nutra/member/profile';
  static const String nutraMemberHealth = '/api/nutra/member/health';
  static const String nutraMemberBmiSubmit = '/api/nutra/member/bmi';
  static const String nutraMemberBodyComposition = '/api/nutra/member/body-composition';
  static String nutraMemberBodyCompositionUpdate(String id) => '/api/nutra/member/body-composition/$id';
  static const String nutraMemberBodyCompositionReports = '/api/nutra/member/body-composition-reports';
  static const String nutraMemberWater = '/api/nutra/member/water';
  static const String nutraMemberWaterAdd = '/api/nutra/member/water/add';
  static const String nutraMemberMeals = '/api/nutra/member/nutrition/meal';
  static const String nutraMemberFeatureAccess = '/api/nutra/member/feature-access';
  static const String nutraSelfServiceStatus = '/api/nutra/member/self-service/status';
  static const String nutraSelfServicePlanLibrary = '/api/nutra/member/self-service/plan-library';
  static const String nutraSelfServiceMyPlans = '/api/nutra/member/self-service/my-plans';
  static String nutraSelfServiceCopyPlan(String id) => '/api/nutra/member/self-service/my-plans/copy/$id';
  static String nutraSelfServicePlan(String id) => '/api/nutra/member/self-service/my-plans/$id';
  static const String nutraMemberTrainer = '/api/nutra/member/trainer';
  static const String nutraMemberSessions = '/api/nutra/member/sessions';
  // Notifications (shared platform endpoints)
  static const String notifications = '/api/notifications';
  static const String notificationsUnreadCount = '/api/notifications/unread-count';
  static const String notificationsMarkAllRead = '/api/notifications/mark-all-read';
  static const String notificationsDeviceToken = '/api/notifications/device-token';
  static String notificationMarkRead(String id) => '/api/notifications/$id/read';
  static String deleteNotification(String id) => '/api/notifications/$id';

  static const String nutraMemberAppointments = '/api/nutra/member/appointments';
  static const String nutraMemberSessionBook = '/api/nutra/member/sessions/book';
  static const String nutraAppointmentProviders = '/api/nutra/member/appointment-providers';
  static String nutraAvailabilitySlots(String id, bool isAdmin) => isAdmin ? '/api/nutra/availability-admin/$id/slots' : '/api/nutra/availability/$id/slots';
  static const String nutraSessionBook = '/api/nutra/session/book';
  static const String nutraMemberWorkouts = '/api/nutra/member/workouts';
  static const String nutraMemberMealPlans = '/api/nutra/member/meal-plans';
  static const String nutraMemberActiveMealPlans = '/api/nutra/member/active-meal-plans'; // Used by Meal Check
  static const String nutraMemberConsultations = '/api/nutra/member/consultation/all';
  static const String nutraMemberActivity = '/api/nutra/member/activity';
  static const String nutraMemberDailyUpdate = '/api/nutra/member/daily-update';
  static const String nutraMemberDailyUpdatesGet = '/api/nutra/member/daily-updates';
  static const String nutraMarketingBanners = '/api/nutra/admin/marketing/banners';
  static const String nutraMarketingOffers = '/api/nutra/admin/marketing/offers';
  static const String nutraMarketingTransformations = '/api/nutra/admin/marketing/transformations';
  static const String nutraMemberTransformationsPost = '/api/nutra/member/marketing/transformations';
  static const String nutraMarketingTestimonials = '/api/nutra/admin/marketing/testimonials';
  static const String nutraMarketingSocial = '/api/nutra/admin/marketing/social-links';
  static const String nutraMemberFeedbackSubmit = '/api/nutra/member/feedback/submit';
  static const String nutraMemberFeedbackMy = '/api/nutra/member/feedback/my';
  static const String nutraOrgProfile = '/api/nutra/org-profile';
  static const String nutraAdminOrgProfile = '/api/nutra/admin/org-profile';
  static const String nutraAdminOrgProfilePublish = '/api/nutra/admin/org-profile/publish';
  static const String nutraAdminOrgProfileMedia = '/api/nutra/admin/org-profile/media';
  static String nutraAdminOrgProfileMediaDelete(String mediaId) => '/api/nutra/admin/org-profile/media/$mediaId';
  static const String nutraAdminFeedbackAll = '/api/nutra/admin/feedback/all';
  static const String nutraMemberEngagement = '/api/nutra/member/engagement';
  static const String nutraMemberLeaderboard = '/api/nutra/member/leaderboard';
  static const String nutraMemberEngagementDailyStatus = '/api/nutra/member/engagement/status';
  static const String nutraMemberEngagementLogDaily = '/api/nutra/member/engagement/log-daily';

  // Specific Workout Member Endpoints
  static const String nutraActiveWorkout = '/api/gym/member/workouts/active-program';
  static String nutraWorkoutDetails(String id) => '/api/gym/member/workouts/$id';
  static const String nutraCompletedWorkouts = '/api/gym/member/completed-workouts';

  // Nutra Nutrition endpoints
  static const String nutraAdminRecipes = '/api/nutra/admin/recipes';
  static const String nutraTrainerRecipes = '/api/nutra/trainer/recipes';
  static const String nutraAdminActivityMonitoring = '/api/nutra/admin/activity-monitoring';
  static String nutraAdminMemberMonitoring(String id) => '/api/nutra/admin/member-monitoring/$id';
  static const String nutraAdminWaterMonitoring = '/api/nutra/admin/water-monitoring';
  static const String nutraAdminWaterTarget = '/api/nutra/admin/water-target';
  static const String nutraTrainerActivityMonitoring = '/api/nutra/trainer/activity-monitoring';
  static const String nutraTrainerUpdateActivity = '/api/nutra/trainer/update-activity';
  static String nutraTrainerMemberMonitoring(String id) => '/api/nutra/trainer/member-monitoring/$id';
  static const String nutraMemberMealLog = '/api/nutra/member/nutrition/meal';
  static const String nutraMemberMealHistory = '/api/nutra/member/nutrition/history';
  static const String nutraMemberNutritionGoals = '/api/nutra/member/nutrition/goals';
  static const String nutraTrainerActiveMealPlans = '/api/nutra/trainer/active-meal-plans';
  static const String nutraAdminActiveMealPlans = '/api/nutra/admin/active-meal-plans';
  static const String nutraTrainerAssignedMealPlans = '/api/nutra/trainer/assigned-meal-plans';
  static const String nutraAdminAssignedMealPlans = '/api/nutra/admin/assigned-meal-plans';
  static const String nutraFoodLibrary = '/api/nutra/admin/food-library';
  static String nutraFoodLibraryItem(String id) => '/api/nutra/admin/food-library/$id';
  static const String nutraTrainerFoodLibrary = '/api/nutra/trainer/food-library';
  static String nutraTrainerFoodLibraryItem(String id) => '/api/nutra/trainer/food-library/$id';
  static const String nutraMealCheckLogs = '/api/nutra/member/nutrition/meal';
  static String nutraRecipeUpdate(String id) => '/api/nutra/admin/recipes/$id';
  static String nutraRecipeDelete(String id) => '/api/nutra/admin/recipes/$id';
  static const String nutraAnalyticsDashboard = '/api/nutra/admin/analytics/dashboard';
  static const String nutraAnalyticsRevenue = '/api/nutra/admin/analytics/revenue';
  static const String nutraAnalyticsMonthlyReport = '/api/nutra/admin/analytics/monthly-report';
  static const String nutraTrainerPerformance = '/api/nutra/admin/reports/trainer-performance';
  static String nutraMemberProgressReport(String id) => '/api/nutra/admin/members/$id/progress-report';
  static String nutraTrainerMemberProgressReport(String id) => '/api/nutra/trainer/members/$id/progress-report';
  static String nutraAdminMemberBloodTests(String id) => '/api/nutra/admin/members/$id/blood-tests';
  static String nutraAdminMemberBloodTestsAssign(String id) => '/api/nutra/admin/members/$id/blood-tests/assign';
  static const String nutraMemberBloodTests = '/api/nutra/member/blood-tests';
  static const String nutraMemberBloodTestUpload = '/api/nutra/member/blood-tests/upload';
  static const String nutraPlanGoalsAdmin = '/api/nutra/admin/plan-goals';
  static const String nutraPlanGoalsTrainer = '/api/nutra/trainer/plan-goals';
  static const String nutraAssignMealPlan = '/api/nutra/admin/plans/assign';
  static String nutraDeleteMealPlan(String id) => '/api/nutra/admin/plans/$id';
  static const String nutraMealPlansAdmin = '/api/nutra/admin/plans';
  static String nutraAdminPlanDownloadPdf(String id) => '/api/nutra/admin/plans/$id/download-pdf';
  static String nutraTrainerPlanDownloadPdf(String id) => '/api/nutra/trainer/plans/$id/download-pdf';


  // Nutra Appointments (Trainer)
  static const String nutraProviderAppointments = '/api/nutra/provider/appointments';
  static String nutraAppointmentAction(String id) => '/api/nutra/appointments/$id/action';
  static const String nutraTrainerWaterMonitoring = '/api/nutra/trainer/water-monitoring';
  static String nutraTrainerWaterTarget(String memberId) => '/api/nutra/trainer/water-target';

  // Gym & Nutra Class endpoints
  static const String gymClasses = '/api/gym/classes';
  static String gymClassUpdate(String id) => '/api/gym/classes/$id';
  static String gymClassDelete(String id) => '/api/gym/classes/$id';
  static String gymClassEnroll(String id) => '/api/gym/classes/$id/enroll';
  static const String gymMyClasses = '/api/gym/classes/my-enrollments';
  static String gymBookClass(String id) => '/api/gym/classes/$id/self-enroll';
  static const String gymClassSession = '/api/gym/class-attendance/session';
  static const String gymClassMark = '/api/gym/class-attendance/mark';
  static const String gymClassBulkMark = '/api/gym/class-attendance/bulk-mark';
  static String gymClassHistory(String classId) => '/api/gym/class-attendance/history/$classId';

  // Gym/Nutra Payments
  static const String gymPayments = '/api/gym/payments';
  static String gymPaymentDelete(String id) => '/api/gym/payments/$id';
  static const String gymPaymentStatistics = '/api/gym/payments/statistics/dashboard';

  // Gym Store / Products / Cart / Orders endpoints
  static const String gymProducts = '/api/gym/products/gym/products';
  static String gymProductDetail(String id) => '/api/gym/products/gym/products/$id';
  static const String gymCart = '/api/gym/cart';
  static const String gymCartAdd = '/api/gym/cart/add';
  static const String gymCartUpdate = '/api/gym/cart/update';
  static const String gymCartRemove = '/api/gym/cart/remove';
  static const String gymOrders = '/api/gym/orders';
  static const String gymOrdersSummary = '/api/gym/orders/summary';
  static String gymOrderCancel(String id) => '/api/gym/orders/$id/cancel';

  // Gym / Nutra Admin Products (inventory management)
  static const String gymAdminProducts = '/api/gym/admin/products';
  static const String gymAdminProductStats = '/api/gym/admin/products/stats';
  static String gymAdminProductUpdate(String id) => '/api/gym/admin/products/$id';
  static String gymAdminProductDelete(String id) => '/api/gym/admin/products/$id';
  static String gymAdminProductToggle(String id) => '/api/gym/admin/products/$id/toggle';
  static const String gymAdminDirectSale = '/api/gym/orders/admin/direct-sale';

  // Gym/Nutra Advertisement Manager
  static const String gymAdvertisements = '/api/gym/advertisements';
  static String gymAdvertisementUpdate(String id) => '/api/gym/advertisements/$id';
  static String gymAdvertisementDelete(String id) => '/api/gym/advertisements/$id';
  static String gymAdvertisementToggle(String id) => '/api/gym/advertisements/$id/toggle';

  // Gym/Nutra Challenges
  static const String gymChallenges = '/api/gym/challenges';
  static String gymChallengeUpdate(String id) => '/api/gym/challenges/$id';
  static String gymChallengeDelete(String id) => '/api/gym/challenges/$id';

  // Nutra Member Membership & Attendance endpoints
  static const String nutraMemberMembershipPlans = '/api/nutra/member/membership-plans';
  static const String nutraRenewalRequest = '/api/nutra/renewal/request';
  // HR / Organization Settings endpoints
  static const String hrSettings = '/api/hr/settings';
  static const String hrSettingsUpload = '/api/hr/settings/upload';
  static const String hrOffices = '/api/hr/offices';
  static String hrOffice(String id) => '/api/hr/offices/$id';
  static const String nutraAdminGamificationConfig = '/api/nutra/admin/gamification/config';
  
  static const String gymPaymentRequest = '/api/gym/payment-requests/member/payment-request';
  static const String gymMyAttendance = '/api/gym/attendance/my';

  // Public APK Platform (App Updates) endpoints
  static const String publicApkApps = '/api/public/apk-platform/apps';
  static String publicApkAppDetail(String appId) => '/api/public/apk-platform/apps/$appId';
  static const String publicApkCheckUpdate = '/api/public/apk-platform/check-update';
  static String publicApkDownload(String versionId, String buildId) =>
      '/api/public/apk-platform/download/$versionId/$buildId';
}

