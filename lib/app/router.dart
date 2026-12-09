// Package imports
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widget_previews.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

// Project imports
import 'package:permission_app/features/authentication/data/auth_repository.dart';
import 'package:permission_app/models/end_user_profile_model.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_history_screen.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_logs_screen.dart';
import 'package:permission_app/features/presentation/admin/admin_shell.dart';
import 'package:permission_app/features/presentation/auth_notifier.dart';
import 'package:permission_app/features/presentation/dormer/dormer_dashboard.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_wizard_screen.dart';
import 'package:permission_app/features/presentation/dormer/student_profile_screen.dart';
import 'package:permission_app/features/presentation/dormer/student_history_screen.dart';
import 'package:permission_app/features/presentation/login_screen.dart';
import 'package:permission_app/features/presentation/widgets/loading_state.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/router/app_router.dart' show studentRoutes;
import 'package:permission_app/features/presentation/admin/room_check_shell.dart';

// File imports
import '../features/presentation/auth_notifier.dart';
import '../features/presentation/dormer/dormer_dashboard.dart';
import '../features/presentation/dormer/student_history_screen.dart';

import '../features/presentation/login_screen.dart';
import '../features/presentation/admin/admin_permit_history_screen.dart';
import '../features/presentation/admin/admin_shell.dart';
import '../features/authentication/data/auth_repository.dart';
import 'package:permission_app/features/presentation/admin/delinquency_tracker_screen.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/features/presentation/dormer/mobile_login.dart';


// Decides where a user should be, given auth status and current location.
// Kept as a pure function so it can be unit tested without Firebase.
//
// Student pages: /home, /permits, /permits/new, /notifications, /profile.
// Admin pages: everything under /admin.
String? redirectFor(AuthStatus status, String location) {
  const publicOnly = {'/splash', '/login'};
  final isAdminPath = location == '/admin' || location.startsWith('/admin/');

  switch (status) {
    case AuthStatus.loading:
      return location == '/splash' ? null : '/splash';

    case AuthStatus.signedOut:
    case AuthStatus.notSetUp:
      return location == '/login' ? null : '/login';

    case AuthStatus.user:
      // Dormers can't see login/splash again, or any admin page.
      if (publicOnly.contains(location) || isAdminPath) return '/home';
      return null;

    case AuthStatus.admin:
      // Admins can only be on /admin pages. This also keeps them out of
      // every student page (/home, /permits, /notifications, ...).
      if (!isAdminPath) return '/admin';
      return null;
  }
}

// Sets up the app's pages and decides who can see which page
GoRouter createRouter(AuthNotifier auth, AuthRepository authRepository) {
  final rootKey = GlobalKey<NavigatorState>();
  // Created once, not on every page build.
  // Assumes PermitService() defaults to FirebaseFirestore.instance.
  final permitService = PermitService();

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) =>
        redirectFor(auth.status, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
        GoRoute(
          path: '/login',
          builder: (context, state) {
            final isMobile = !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS);
            return isMobile
                ? MobileLoginScreen(authRepository: authRepository)
                : LoginScreen(authRepository: authRepository);
          },
        ),


      // Student shell with bottom tabs, defined once in app_router.dart.
      ...studentRoutes(
        
        rootKey,
        displayName: () => 'Dormer', // fallback
        displayNameStream: FirebaseAuth.instance.authStateChanges().asyncExpand( //reads given_name and surname
          (user) {
            if (user == null) return Stream.value('Dormer');
            return FirebaseFirestore.instance
                .collection('end_user_profiles')
                .doc(user.uid)
                .snapshots()
                .map((doc) {
              final data = doc.data();
              if (data == null) return 'Dormer';
              final given = (data['given_name'] as String? ?? '').trim();
              final surname = (data['surname'] as String? ?? '').trim();
              final full = '$given $surname'.trim();
              return full.isEmpty ? 'Dormer' : full;
            });
          },
        ),
        hasPending: () async {
          final u = FirebaseAuth.instance.currentUser;
          return u != null && await permitService.hasPendingPermit(u.uid);
        },
        homeBuilder: (_) {
          final user = FirebaseAuth.instance.currentUser;
          // Can briefly be null while signing out; the redirect fixes it.
          if (user == null) return const SplashScreen();

          final name = user.displayName?.trim();
          return StudentHomeScreen(
            service: permitService,
            userId: user.uid,
            // TODO: use given_name from end_user_profiles/{uid}.
            displayName: (name == null || name.isEmpty) ? 'Dormer' : name,
          );
        },
        newPermitBuilder: (_) {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          return PermitWizardScreen(
            userId: uid,
            loadFiler: () => authRepository.loadFiler(uid!),
            createPermit: (req, {lateReason}) => permitService.createPermit(
              PermitModel(
                id: '', // firestore assigns the real id
                userId: req.userId,
                surname: req.filer.surname,
                givenName: req.filer.givenName,
                roomNum: req.filer.roomNum,
                floor: req.filer.floor,
                wing: req.filer.wing,
                permitType: req.type,
                destination: req.destination,
                purpose: req.purpose,
                emergencyContactPerson: req.contactPerson,
                emergencyContactNum: req.contactNumber,
                expectedTimeIn: req.expectedReturnUtc,
                createdAt: filingNow(), // overwritten by the server timestamp
                isLateFiling: lateReason != null,
                lateFilingReason: lateReason,
              ),
              lateReason: lateReason,
            ),
          );
        },
        historyBuilder: (_) {
          final user = FirebaseAuth.instance.currentUser;
          if (user == null) return const SplashScreen();
          return StudentHistoryScreen(service: permitService, userId: user.uid);
        },
        profileBuilder: (_) {
          final user = FirebaseAuth.instance.currentUser;
          if (user == null) return const SplashScreen();
          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('end_user_profiles')
                .doc(user.uid)
                .snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) return const LoadingState();
              final profile = EndUserProfileModel.fromFirestore(
                snap.data!.data() ?? {},
                id: user.uid,
              );
              return StudentProfileScreen(
                profile: profile,
                email: user.email ?? '',
                authRepository: authRepository,
              );
            },
          );
        },
      ),

      GoRoute(path: '/admin', redirect: (_, _) => '/admin/permit-logs'),

      ShellRoute(
        builder: (context, state, child) => AdminShell(
          email: FirebaseAuth.instance.currentUser?.email ?? '',
          onLogout: authRepository.signOut,
          currentPath: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/admin/permit-logs',
            builder: (_, _) => const PermitLogsScreen(),
          ),
          GoRoute(
            path: '/admin',
            builder: (context, _) => const PermitLogsScreen(),
          ),
          GoRoute(
            path: '/admin/room-check',
            builder: (_, _) => const RoomCheckPage(),
          ),
          GoRoute(
            path: '/admin/delinquency-tracker',
            builder: (_, _) => const DelinquencyTrackerScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/admin/permit-history',
        builder: (context, state) => const AdminPermitHistoryScreen(),
      ),
    ],
  );
}

/// Shown while the auth state is still loading.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

//Preview of the Splash Screen
@Preview(name: 'Splash Screen Preview')
Widget splashScreenPreview() {
  return const SplashScreen();
}
