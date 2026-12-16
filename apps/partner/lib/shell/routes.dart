import 'package:sb_core/sb_core.dart';

/// Route paths and deep-link helpers shared by the router and screens.
const kLoadingPath = '/loading';
const kSignInPath = '/sign-in';
const kVerifyPath = '/verify';
const kChangePasswordPath = '/change-password';
const kHomePath = '/';
const kCalendarPath = '/calendar';
const kStaffPath = '/staff';
const kGalleryPath = '/gallery';
const kMorePath = '/more';
const kBookingPath = '/booking/:id';

/// Table of routes and their permitted roles. The nav hides destinations with the same table.
/// Paths missing from this table default to allowing all authenticated roles.
final Map<String, Set<Role>> kRouteAllowedRoles = {
  kStaffPath: {Role.owner, Role.manager},
  '/staff/add': {Role.owner},
  '/earnings/detail': {Role.owner},
  '/settings': {Role.owner, Role.manager},
};

/// Paths that belong to the sign-in flow. They are never saved as a deep link.
const kAuthPaths = {kLoadingPath, kSignInPath, kVerifyPath, kChangePasswordPath};

/// Returns [from] only if it is a safe in-app link (no scheme or host, not an auth path).
String? safeFromTarget(String? from) {
  if (from == null || !from.startsWith('/') || from.startsWith('//')) return null;
  final uri = Uri.tryParse(from);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (kAuthPaths.contains(uri.path)) return null;
  return from;
}

/// Builds `path?from=<link>` (or just `path` when there is no link to keep).
String withFrom(String path, String? from) {
  final safe = safeFromTarget(from);
  return safe == null ? path : Uri(path: path, queryParameters: {'from': safe}).toString();
}
