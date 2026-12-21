import 'package:flutter/material.dart';

import '../controllers/auth_controller.dart';
import '../services/debug_log_store.dart';
import '../services/storage_service.dart';
import '../theme/khemra_theme.dart';
import '../widgets/debug_log_sheet.dart';
import '../widgets/khemra_emblem.dart';

enum _LoginMode { phoneOtp, admin }

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authController,
    required this.debugLog,
  });

  final AuthController authController;
  final DebugLogStore debugLog;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  _LoginMode _mode = _LoginMode.phoneOtp;

  late final TextEditingController _baseUrlController;
  late final TextEditingController _phoneController;
  late final TextEditingController _pinController;
  late final TextEditingController _fullnameController;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _otpRequested = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(
      text: widget.authController.baseUrl,
    );
    _phoneController = TextEditingController(
      text: widget.authController.lastPhone,
    );
    _pinController = TextEditingController(text: '123456');
    _fullnameController = TextEditingController(
      text: widget.authController.lastFullname,
    );
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _fullnameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _saveBaseUrl() async {
    await widget.authController.updateBaseUrl(_baseUrlController.text);
    _baseUrlController.text = widget.authController.baseUrl;
  }

  Future<void> _handleSendOtp() async {
    await _saveBaseUrl();
    final ok = await widget.authController.sendOtp(_phoneController.text);
    if (ok && mounted) {
      setState(() => _otpRequested = true);
    }
  }

  Future<void> _handleVerifyOtp() async {
    await _saveBaseUrl();
    await widget.authController.verifyOtpAndLogin(
      phoneNumber: _phoneController.text,
      pinCode: _pinController.text,
      fullname: _fullnameController.text,
    );
  }

  Future<void> _handleAdminLogin() async {
    await _saveBaseUrl();
    await widget.authController.adminLogin(
      username: _usernameController.text,
      password: _passwordController.text,
    );
  }

  Future<void> _handleHealthCheck() async {
    await _saveBaseUrl();
    await widget.authController.checkServerHealth();
  }

  void _applyBaseUrlPreset(String url) {
    _baseUrlController.text = url;
    widget.authController.updateBaseUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.authController,
      builder: (context, _) {
        final auth = widget.authController;

        return Scaffold(
          backgroundColor: KhemraColors.canvas,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand hero header card (matches Khemra navy aesthetic)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: KhemraColors.navyPrimary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            const KhemraEmblem(size: 52, isActive: true),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ខេមរាបុត្រ',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      fontFamilyFallback:
                                          KhemraTheme.fontFallbacks,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Khemra AI Live • Voice Test App',
                                    style: TextStyle(
                                      color: Color(0xFFB9C6E4),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => showDebugLogSheet(
                                context,
                                store: widget.debugLog,
                              ),
                              tooltip: 'Debug Logs',
                              icon: const Icon(
                                Icons.terminal_rounded,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Editable API Base URL card (§2 & §6.1)
                      _SectionCard(
                        title: 'Backend Server (API_BASE_URL)',
                        icon: Icons.dns_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _baseUrlController,
                              keyboardType: TextInputType.url,
                              autocorrect: false,
                              onEditingComplete: _saveBaseUrl,
                              decoration: InputDecoration(
                                hintText: StorageService.defaultBaseUrl,
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.check_rounded),
                                  tooltip: 'Save Base URL',
                                  onPressed: _saveBaseUrl,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _PresetChip(
                                  label: 'Dev Server (khemra-dev-api)',
                                  isSelected:
                                      auth.baseUrl ==
                                      StorageService.devServerBaseUrl,
                                  onTap: () => _applyBaseUrlPreset(
                                    StorageService.devServerBaseUrl,
                                  ),
                                ),
                                _PresetChip(
                                  label: 'LAN Wi-Fi (172.16.10.197)',
                                  isSelected:
                                      auth.baseUrl ==
                                      'http://172.16.10.197:8000',
                                  onTap: () => _applyBaseUrlPreset(
                                    'http://172.16.10.197:8000',
                                  ),
                                ),
                                _PresetChip(
                                  label: 'USB / Localhost (127.0.0.1)',
                                  isSelected:
                                      auth.baseUrl == 'http://127.0.0.1:8000',
                                  onTap: () => _applyBaseUrlPreset(
                                    'http://127.0.0.1:8000',
                                  ),
                                ),
                                _PresetChip(
                                  label: 'Emulator (10.0.2.2)',
                                  isSelected:
                                      auth.baseUrl == 'http://10.0.2.2:8000',
                                  onTap: () => _applyBaseUrlPreset(
                                    'http://10.0.2.2:8000',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed:
                                    auth.isBusy ? null : _handleHealthCheck,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.monitor_heart_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Test /health/',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Login mode card
                      _SectionCard(
                        title: 'Sign In',
                        icon: Icons.lock_outline_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Mode toggle: Phone OTP vs Admin
                            SegmentedButton<_LoginMode>(
                              segments: const [
                                ButtonSegment(
                                  value: _LoginMode.phoneOtp,
                                  label: Text('Phone OTP'),
                                  icon: Icon(Icons.sms_outlined, size: 17),
                                ),
                                ButtonSegment(
                                  value: _LoginMode.admin,
                                  label: Text('Admin Login'),
                                  icon: Icon(
                                    Icons.admin_panel_settings_outlined,
                                    size: 17,
                                  ),
                                ),
                              ],
                              selected: {_mode},
                              onSelectionChanged: (selection) {
                                auth.clearMessages();
                                setState(() => _mode = selection.first);
                              },
                            ),
                            const SizedBox(height: 16),

                            if (auth.errorMessage != null) ...[
                              _StatusBanner(
                                message: auth.errorMessage!,
                                isError: true,
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (auth.infoMessage != null) ...[
                              _StatusBanner(
                                message: auth.infoMessage!,
                                isError: false,
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (_mode == _LoginMode.phoneOtp) ...[
                              TextField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(
                                  labelText: 'Phone Number',
                                  hintText: '+85512345678',
                                  prefixIcon: Icon(Icons.phone_outlined),
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: auth.isBusy ? null : _handleSendOtp,
                                icon: auth.isBusy && !_otpRequested
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.send_rounded, size: 17),
                                label: const Text('Step 1: Send OTP'),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _pinController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'OTP Pin Code',
                                  hintText: '123456',
                                  helperText: 'Local dev fixed OTP: 123456',
                                  prefixIcon: Icon(Icons.pin_outlined),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _fullnameController,
                                decoration: const InputDecoration(
                                  labelText: 'Full Name (optional)',
                                  hintText: 'AI Live Tester',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed:
                                    auth.isBusy ? null : _handleVerifyOtp,
                                icon: auth.isBusy
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.verified_user_outlined,
                                        size: 18,
                                      ),
                                label: const Text('Step 2: Verify & Login'),
                              ),
                            ] else ...[
                              const Text(
                                'Admin/Staff only (/api/v1/auth/login). Standard mobile users receive HTTP 403 and should use Phone OTP.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: KhemraColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _usernameController,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Admin Username',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  prefixIcon: const Icon(Icons.key_outlined),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed:
                                    auth.isBusy ? null : _handleAdminLogin,
                                icon: auth.isBusy
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.login_rounded, size: 18),
                                label: const Text('Admin Login'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhemraColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: KhemraColors.navyPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.onTap,
    this.isSelected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? KhemraColors.navyPrimary
              : KhemraColors.drawerHighlight,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : KhemraColors.navyPrimary,
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError
            ? KhemraColors.liveRedSoft
            : KhemraColors.positiveGreenSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            size: 18,
            color: isError ? KhemraColors.liveRed : KhemraColors.positiveGreen,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: isError
                    ? KhemraColors.liveRed
                    : KhemraColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
