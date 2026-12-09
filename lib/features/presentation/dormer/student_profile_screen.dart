// Package imports
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/features/authentication/data/auth_repository.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';
import 'package:permission_app/features/presentation/widgets/change_password_dialog.dart';
import 'package:permission_app/features/presentation/widgets/change_phone_dialog.dart';
import 'package:permission_app/models/end_user_profile_model.dart';
import 'package:permission_app/theme/app_theme.dart';

const _maxContentWidth = 480.0;
const _cardSurface = Color.fromARGB(255, 255, 255, 255);
const _avatarBg = Color(0xFFF3CED8);

class StudentProfileScreen extends StatelessWidget {
  const StudentProfileScreen({
    super.key,
    required this.profile,
    required this.email,
    required this.authRepository,
  });

  final EndUserProfileModel profile;
  final String email;
  final AuthRepository authRepository;

  String get _fullName => '${profile.givenName} ${profile.surname}'.trim();

  String get _initials {
    final g = profile.givenName.trim();
    final s = profile.surname.trim();
    if (g.isEmpty && s.isEmpty) return 'U';
    return '${g.isNotEmpty ? g[0] : ''}${s.isNotEmpty ? s[0] : ''}'.toUpperCase();
  }

  String get _wingLabel {
    final w = profile.wing.trim();
    if (w.isEmpty) return '';
    return w
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}')
        .join(' ');
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        key: const Key('logout_confirm_dialog'),
        title: 'Log out',
        maxWidth: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to log out of your account?',
              style: TextStyle(color: AppColors.ink.withValues(alpha: 0.75)),
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  TextButton(
                    key: const Key('logout_cancel_button'),
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    key: const Key('logout_confirm_button'),
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Log Out'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await authRepository.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    const primary = AppColors.flow;
    final roomAndWing = [
      if (profile.roomNum.isNotEmpty) 'Room ${profile.roomNum}',
      if (_wingLabel.isNotEmpty) _wingLabel,
    ].join(' | ');

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const SizedBox(height: AppSpacing.md),
            // Profile card with overlapping circular initials avatar
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 36),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    48,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: _cardSurface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _fullName.isEmpty ? 'Dormer' : _fullName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (roomAndWing.isNotEmpty)
                        Text(
                          roomAndWing,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.ink.withValues(alpha: 0.7),
                          ),
                        ),
                      if (email.isNotEmpty)
                        Text(
                          email,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.ink.withValues(alpha: 0.7),
                          ),
                        ),
                      if (profile.phoneNum.isNotEmpty)
                        Text(
                          profile.phoneNum,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.ink.withValues(alpha: 0.7),
                          ),
                        ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 36,
                  backgroundColor: _avatarBg,
                  child: const Text(
                    '',
                  ),
                ),
                CircleAvatar(
                  radius: 36,
                  backgroundColor: _avatarBg,
                  child: Text(
                    _initials,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Settings card
            Container(
              decoration: BoxDecoration(
                color: _cardSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _ProfileTile(
                    key: const Key('change_password_tile'),
                    icon: Icons.lock_outline,
                    label: 'Change Password',
                    iconColor: primary,
                    onTap: () async {
                      final updated = await showChangePasswordDialog(
                        context,
                        authRepository: authRepository,
                      );
                      if (updated == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Password updated successfully.'),
                          ),
                        );
                      }
                    },
                  ),
                  Divider(
                    height: 1,
                    indent: AppSpacing.md,
                    endIndent: AppSpacing.md,
                    color: AppColors.ink.withValues(alpha: 0.12),
                  ),
                  _ProfileTile(
                    key: const Key('change_phone_tile'),
                    icon: Icons.phone_outlined,
                    label: 'Change Phone Number',
                    iconColor: primary,
                    onTap: () async {
                      final updated = await showChangePhoneDialog(
                        context,
                        authRepository: authRepository,
                        currentPhone: profile.phoneNum,
                      );
                      if (updated == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Phone number updated.'),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Log Out card
            Container(
              decoration: BoxDecoration(
                color: _cardSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: _ProfileTile(
                key: const Key('logout_tile'),
                icon: Icons.logout,
                label: 'Log Out',
                iconColor: primary,
                showChevron: false,
                onTap: () => _confirmLogout(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    super.key,
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.onTap,
    this.showChevron = true,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (showChevron)
              Icon(
                Icons.chevron_right,
                color: AppColors.ink.withValues(alpha: 0.5),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
