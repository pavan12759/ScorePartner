import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/location_hierarchy.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/storage_service.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/places_autocomplete_field.dart';
import '../main/main_navigation.dart';

class UserOnboardingScreen extends StatefulWidget {
  const UserOnboardingScreen({super.key, this.onCompletedBuilder});

  @visibleForTesting
  final WidgetBuilder? onCompletedBuilder;

  @visibleForTesting
  static String? validateFullName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Please enter your full name';
    if (trimmed.length < 2) return 'Name must be at least 2 characters';
    return null;
  }

  @visibleForTesting
  static String? validateLocation(String? value) {
    if ((value ?? '').trim().isEmpty) return 'Please enter your city or ground';
    return null;
  }

  @visibleForTesting
  static String? validateOptionalPhone(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    final digitsOnly = trimmed.replaceAll(RegExp(r'[\s\-\(\)\+]'), '');
    if (!RegExp(r'^\d{10,15}$').hasMatch(digitsOnly)) {
      return 'Enter a valid 10-digit mobile number';
    }
    return null;
  }

  @visibleForTesting
  static String? validateOptionalInstagram(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains(' ')) return 'Instagram ID cannot contain spaces';
    return null;
  }

  @visibleForTesting
  static int calculateAge(DateTime dob, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    int age = ref.year - dob.year;
    if (ref.month < dob.month ||
        (ref.month == dob.month && ref.day < dob.day)) {
      age--;
    }
    return age < 0 ? 0 : age;
  }

  @override
  State<UserOnboardingScreen> createState() => _UserOnboardingScreenState();
}

class _UserOnboardingScreenState extends State<UserOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _bioController = TextEditingController();
  final _instagramController = TextEditingController();

  String _selectedRole = 'Batsman';
  String _selectedGender = 'Male';
  String _selectedBattingStyle = 'Right-hand';
  String _selectedBowlingStyle = 'Medium';
  String _profileImageUrl = '';
  DateTime? _selectedDate;
  bool _dobValidationError = false;
  bool _isUploadingPhoto = false;
  bool _isSaving = false;
  bool _hasExistingPhone = false;
  String _selectedDistrict = '';
  String _selectedState = '';
  String _selectedCountry = '';

  static const List<({String label, IconData icon})> _genders = [
    (label: 'Male', icon: Icons.male_rounded),
    (label: 'Female', icon: Icons.female_rounded),
    (label: 'Other', icon: Icons.person_rounded),
  ];

  static const List<({String label, String hint, IconData icon})> _roles = [
    (label: 'Batsman', hint: 'Run machine', icon: Icons.sports_cricket_rounded),
    (label: 'Bowler', hint: 'Wicket hunter', icon: Icons.sports_baseball_rounded),
    (label: 'All-rounder', hint: '360° impact', icon: Icons.bolt_rounded),
    (
      label: 'Wicket Keeper',
      hint: 'Safe hands',
      icon: Icons.sports_handball_rounded,
    ),
  ];

  static const List<String> _battingStyles = ['Right-hand', 'Left-hand'];
  static const List<String> _bowlingStyles = ['Fast', 'Medium', 'Spin', 'None'];

  @override
  void initState() {
    super.initState();
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user != null) {
      if (user.name.isNotEmpty) _nameController.text = user.name;
      if (user.location.isNotEmpty) _locationController.text = user.location;
      _selectedDistrict = user.district;
      _selectedState = user.state;
      _selectedCountry = user.country;
      if (user.instagramUrl.isNotEmpty) {
        _instagramController.text = user.instagramUrl;
      }
      if (user.bio.isNotEmpty) _bioController.text = user.bio;
      if (user.profileImageUrl.isNotEmpty) {
        _profileImageUrl = user.profileImageUrl;
      }
      if (user.phoneNumber.trim().isNotEmpty) {
        _phoneController.text = user.phoneNumber;
        _hasExistingPhone = true;
      }
      final gMatch = _genders.where(
        (g) => g.label.toLowerCase() == user.gender.toLowerCase(),
      );
      if (gMatch.isNotEmpty) _selectedGender = gMatch.first.label;

      final rMatch = _roles.where(
        (r) => r.label.toLowerCase() == user.role.toLowerCase(),
      );
      if (rMatch.isNotEmpty) _selectedRole = rMatch.first.label;

      final batMatch = _battingStyles.where(
        (b) => b.toLowerCase() == user.battingStyle.toLowerCase(),
      );
      if (batMatch.isNotEmpty) _selectedBattingStyle = batMatch.first;

      final bowlMatch = _bowlingStyles.where(
        (b) => b.toLowerCase() == user.bowlingStyle.toLowerCase(),
      );
      if (bowlMatch.isNotEmpty) _selectedBowlingStyle = bowlMatch.first;

      if (user.dob != null &&
          user.dob!.year >= 1940 &&
          user.dob!.isBefore(DateTime.now().subtract(const Duration(days: 365 * 4)))) {
        _selectedDate = user.dob;
      }
    }

    _nameController.addListener(_onFormChanged);
    _locationController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFormChanged);
    _locationController.removeListener(_onFormChanged);
    _nameController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _bioController.dispose();
    _instagramController.dispose();
    super.dispose();
  }

  int get _completedRequiredCount {
    int count = 0;
    if (UserOnboardingScreen.validateFullName(_nameController.text) == null) {
      count++;
    }
    if (_selectedDate != null) count++;
    if (UserOnboardingScreen.validateLocation(_locationController.text) == null) {
      count++;
    }
    return count;
  }

  Future<void> _showPhotoPickerSheet(UserModel? user) async {
    if (_isUploadingPhoto || _isSaving) return;
    final th = ThemeHelper.of(context);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: th.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22.r)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 20.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Profile Photo',
                  style: TextStyle(
                    fontSize: 17.sp,
                    fontWeight: FontWeight.w800,
                    color: th.textPrimary,
                  ),
                ),
                SizedBox(height: 14.h),
                if (!kIsWeb)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          AppTheme.primaryOrange.withValues(alpha: 0.14),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                    title: const Text('Take Photo'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _pickPhoto(user?.uid ?? 'onboarding', ImageSource.camera);
                    },
                  ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.14),
                    child: const Icon(
                      Icons.photo_library_rounded,
                      color: Color(0xFF7C3AED),
                    ),
                  ),
                  title: const Text('Choose from Gallery'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickPhoto(user?.uid ?? 'onboarding', ImageSource.gallery);
                  },
                ),
                if (_profileImageUrl.isNotEmpty)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.redAccent.withValues(alpha: 0.12),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                      ),
                    ),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() => _profileImageUrl = '');
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickPhoto(String uid, ImageSource source) async {
    setState(() => _isUploadingPhoto = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final storage = StorageService.instance;
      final file = await storage.pickImage(source);
      if (file == null) return;
      final dataUrl = await storage.uploadProfileImage(uid, file);
      if (!mounted) return;
      if (dataUrl != null && dataUrl.isNotEmpty) {
        setState(() => _profileImageUrl = dataUrl);
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not process photo: $e')),
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final initial = _selectedDate ?? DateTime(now.year - 20, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? DateTime(2000) : initial,
      firstDate: DateTime(1940),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _dobValidationError = false;
      });
    }
  }

  Future<void> _saveProfile() async {
    if (_isSaving) return;

    final formValid = _formKey.currentState?.validate() ?? false;
    final hasDob = _selectedDate != null;
    setState(() => _dobValidationError = !hasDob);

    if (!formValid || !hasDob) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Please complete all required (*) fields'),
            backgroundColor: Color(0xFFFF3B5C),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserModel = authProvider.user;
    final messenger = ScaffoldMessenger.of(context);

    if (currentUserModel == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Session expired. Please login again.')),
      );
      return;
    }

    final rawPhone = _phoneController.text.trim();
    final finalPhone = _hasExistingPhone
        ? currentUserModel.phoneNumber
        : rawPhone;

    setState(() => _isSaving = true);
    try {
      final age = UserOnboardingScreen.calculateAge(_selectedDate!);
      final locationText = _locationController.text.trim();
      final resolvedLoc = LocationHierarchy.resolve(
        location: locationText,
        district: _selectedDistrict,
        state: _selectedState,
        country: _selectedCountry,
      );
      final updatedUser = currentUserModel.copyWith(
        name: _nameController.text.trim(),
        phoneNumber: finalPhone,
        role: _selectedRole.toLowerCase(),
        gender: _selectedGender,
        dob: _selectedDate,
        battingStyle: _selectedBattingStyle.toLowerCase(),
        bowlingStyle: _selectedBowlingStyle.toLowerCase(),
        age: age,
        location: locationText,
        district: resolvedLoc.district,
        state: resolvedLoc.state,
        country: resolvedLoc.country,
        instagramUrl: _instagramController.text.trim(),
        bio: _bioController.text.trim(),
        profileImageUrl: _profileImageUrl,
        isVerified: currentUserModel.isVerified,
        isProfileComplete: true,
      );

      await authProvider.updateUserProfile(updatedUser);

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder:
              widget.onCompletedBuilder ?? (context) => const MainNavigation(),
        ),
        (route) => false,
      );

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Welcome to ScorePartner! 🏏'),
          backgroundColor: Color(0xFFFF6B35),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to save profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final isDark = th.isDark;
    final user = context.watch<AuthProvider>().user;
    final progress = _completedRequiredCount / 3.0;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [
                    Color(0xFF0B0E1A),
                    Color(0xFF141B30),
                    Color(0xFF1A1633),
                  ]
                : const [
                    Color(0xFFFFFBF7),
                    Color(0xFFFFF4EA),
                    Color(0xFFF6F7FC),
                  ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 28.h),
                child: Form(
                  key: _formKey,
                  onChanged: () =>
                      ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeroHeader(th, user, progress),
                      SizedBox(height: 18.h),
                      _buildAvatarCard(th, user),
                      SizedBox(height: 16.h),
                      _buildBasicDetailsCard(th),
                      SizedBox(height: 16.h),
                      _buildBioSocialCard(th),
                      SizedBox(height: 16.h),
                      _buildCricketProfileCard(th),
                      SizedBox(height: 24.h),
                      _buildSubmitButton(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(ThemeHelper th, UserModel? user, double progress) {
    final completed = _completedRequiredCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF6B00), Color(0xFFFF4D00)],
                  ),
                  borderRadius: BorderRadius.circular(100.r),
                ),
                child: Text(
                  'PLAYER CARD SETUP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
            SizedBox(width: 8.w),
            Flexible(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: th.cardBg,
                  borderRadius: BorderRadius.circular(100.r),
                  border: Border.all(color: th.borderColor),
                ),
                child: Text(
                  '$completed/3 Required',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w700,
                    color: completed == 3
                        ? const Color(0xFF10B981)
                        : AppTheme.primaryOrange,
                  ),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        Text(
          'Complete Your Profile',
          style: TextStyle(
            fontSize: 24.sp,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.4,
            color: th.textPrimary,
          ),
        ),
        SizedBox(height: 4.h),
        Text(
          'Add your identity & cricket role to unlock matches, tournaments, and player stats.',
          style: TextStyle(
            fontSize: 12.5.sp,
            height: 1.4,
            color: th.textSecondary,
          ),
        ),
        if (user != null &&
            (user.email.isNotEmpty ||
                user.phoneNumber.isNotEmpty ||
                user.spPId.isNotEmpty)) ...[
          SizedBox(height: 10.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 6.h,
            children: [
              if (user.email.isNotEmpty)
                _buildInfoChip(
                  th,
                  icon: Icons.verified_rounded,
                  iconColor: const Color(0xFF10B981),
                  label: user.email,
                ),
              if (user.phoneNumber.isNotEmpty)
                _buildInfoChip(
                  th,
                  icon: Icons.phone_android_rounded,
                  iconColor: AppTheme.primaryOrange,
                  label: user.phoneNumber,
                ),
              if (user.spPId.isNotEmpty)
                _buildInfoChip(
                  th,
                  icon: Icons.badge_outlined,
                  iconColor: const Color(0xFF7C3AED),
                  label: user.spPId,
                ),
            ],
          ),
        ],
        SizedBox(height: 12.h),
        ClipRRect(
          borderRadius: BorderRadius.circular(100.r),
          child: LinearProgressIndicator(
            value: progress.clamp(0.08, 1.0),
            minHeight: 5.h,
            backgroundColor: th.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
            valueColor: AlwaysStoppedAnimation<Color>(
              completed == 3 ? const Color(0xFF10B981) : AppTheme.primaryOrange,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoChip(
    ThemeHelper th, {
    required IconData icon,
    required Color iconColor,
    required String label,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(color: th.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.sp, color: iconColor),
          SizedBox(width: 5.w),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w600,
                color: th.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarCard(ThemeHelper th, UserModel? user) {
    final avatarSize = 96.w;
    return _sectionCard(
      th,
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _showPhotoPickerSheet(user),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: avatarSize,
                  height: avatarSize,
                  padding: EdgeInsets.all(3.w),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFFFF6B00), Color(0xFF7C3AED)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: ClipOval(
                    child: Container(
                      color: th.containerColor,
                      alignment: Alignment.center,
                      child: _isUploadingPhoto
                          ? const CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppTheme.primaryOrange,
                            )
                          : ImageUtils.buildProfileImage(
                              _profileImageUrl,
                              avatarSize,
                              fallbackIcon: Icons.person_rounded,
                              fallbackColor: th.textSecondary,
                            ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.all(6.w),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange,
                      shape: BoxShape.circle,
                      border: Border.all(color: th.cardBg, width: 2),
                    ),
                    child: Icon(
                      Icons.camera_alt_rounded,
                      color: Colors.white,
                      size: 15.sp,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _profileImageUrl.isEmpty
                      ? 'Add Profile Photo'
                      : 'Looking Sharp!',
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    color: th.textPrimary,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  'Shown on scorecards, team rosters, and tournament performer posters.',
                  style: TextStyle(
                    fontSize: 11.5.sp,
                    height: 1.35,
                    color: th.textSecondary,
                  ),
                ),
                SizedBox(height: 8.h),
                InkWell(
                  onTap: () => _showPhotoPickerSheet(user),
                  borderRadius: BorderRadius.circular(100.r),
                  child: Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 11.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                    child: Text(
                      _profileImageUrl.isEmpty
                          ? 'Upload Photo'
                          : 'Change Photo',
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicDetailsCard(ThemeHelper th) {
    final calculatedAge = _selectedDate == null
        ? null
        : UserOnboardingScreen.calculateAge(_selectedDate!);

    return _sectionCard(
      th,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(th, Icons.person_outline_rounded, 'Basic Details'),
          SizedBox(height: 14.h),

          // Full Name *
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecoration(
              th,
              label: 'Full Name *',
              hint: 'e.g. Rohit Sharma',
              icon: Icons.badge_outlined,
            ),
            validator: UserOnboardingScreen.validateFullName,
          ),
          SizedBox(height: 14.h),

          // Mobile Number (optional when signing up via Email/Google)
          if (!_hasExistingPhone) ...[
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: _inputDecoration(
                th,
                label: 'Mobile Number (Optional)',
                hint: '10-digit number for squad invites',
                icon: Icons.phone_outlined,
              ),
              validator: UserOnboardingScreen.validateOptionalPhone,
            ),
            SizedBox(height: 14.h),
          ],

          // Gender * pills
          Text(
            'Gender *',
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w700,
              color: th.textSecondary,
            ),
          ),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: _genders.map((g) {
              final selected = _selectedGender == g.label;
              return _buildChoiceChipPill(
                th,
                label: g.label,
                icon: g.icon,
                selected: selected,
                onTap: () => setState(() => _selectedGender = g.label),
              );
            }).toList(),
          ),
          SizedBox(height: 14.h),

          // Date of Birth *
          InkWell(
            onTap: _pickDateOfBirth,
            borderRadius: BorderRadius.circular(14.r),
            child: InputDecorator(
              decoration: _inputDecoration(
                th,
                label: 'Date of Birth *',
                hint: 'Select Date',
                icon: Icons.calendar_today_rounded,
              ).copyWith(
                errorText: _dobValidationError
                    ? 'Please select your date of birth'
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedDate == null
                          ? 'Tap to pick date of birth'
                          : DateFormat('dd MMM yyyy').format(_selectedDate!),
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: _selectedDate == null
                            ? FontWeight.w400
                            : FontWeight.w600,
                        color: _selectedDate == null
                            ? th.textSecondary
                            : th.textPrimary,
                      ),
                    ),
                  ),
                  if (calculatedAge != null)
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Text(
                        '$calculatedAge yrs',
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF10B981),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: 14.h),

          // Location / City *
          PlacesAutocompleteField(
            label: 'Location / City *',
            hint: 'Search your city or home ground',
            controller: _locationController,
            validator: UserOnboardingScreen.validateLocation,
            onPlaceSelected: (mainText, secondaryText, _, _) {
              final combined = secondaryText.trim().isEmpty
                  ? mainText
                  : '$mainText, $secondaryText';
              final parsed = LocationHierarchy.resolve(location: combined);
              _selectedDistrict = parsed.district;
              _selectedState = parsed.state;
              _selectedCountry = parsed.country;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBioSocialCard(ThemeHelper th) {
    return _sectionCard(
      th,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            th,
            Icons.auto_awesome_outlined,
            'Bio & Social (Optional)',
          ),
          SizedBox(height: 14.h),
          TextFormField(
            controller: _bioController,
            maxLines: 2,
            maxLength: 150,
            decoration: _inputDecoration(
              th,
              label: 'Player Bio',
              hint: 'Opening batter • Loves chasing targets under lights 🏏',
              icon: Icons.edit_note_rounded,
            ),
          ),
          SizedBox(height: 8.h),
          TextFormField(
            controller: _instagramController,
            decoration: _inputDecoration(
              th,
              label: 'Instagram ID',
              hint: '@your_username',
              icon: Icons.alternate_email_rounded,
            ),
            validator: UserOnboardingScreen.validateOptionalInstagram,
          ),
        ],
      ),
    );
  }

  Widget _buildCricketProfileCard(ThemeHelper th) {
    return _sectionCard(
      th,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            th,
            Icons.sports_cricket_rounded,
            'Cricket Profile',
          ),
          SizedBox(height: 14.h),
          Text(
            'Playing Role *',
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w700,
              color: th.textSecondary,
            ),
          ),
          SizedBox(height: 8.h),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 280;
              final tileW = twoCols
                  ? (constraints.maxWidth - 10.w) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 10.w,
                runSpacing: 10.h,
                children: _roles.map((r) {
                  final selected = _selectedRole == r.label;
                  return SizedBox(
                    width: tileW,
                    child: InkWell(
                      onTap: () => setState(() => _selectedRole = r.label),
                      borderRadius: BorderRadius.circular(14.r),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: EdgeInsets.all(11.w),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.primaryOrange.withValues(alpha: 0.12)
                              : th.containerColor,
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: selected
                                ? AppTheme.primaryOrange
                                : th.borderColor,
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(7.w),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.primaryOrange
                                    : th.cardBg,
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              child: Icon(
                                r.icon,
                                size: 17.sp,
                                color: selected
                                    ? Colors.white
                                    : th.textSecondary,
                              ),
                            ),
                            SizedBox(width: 9.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5.sp,
                                      fontWeight: FontWeight.w800,
                                      color: th.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    r.hint,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      color: th.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          SizedBox(height: 16.h),

          // Batting Style *
          Text(
            'Batting Style *',
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w700,
              color: th.textSecondary,
            ),
          ),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: _battingStyles.map((style) {
              return _buildChoiceChipPill(
                th,
                label: style,
                icon: Icons.sports_cricket_outlined,
                selected: _selectedBattingStyle == style,
                onTap: () => setState(() => _selectedBattingStyle = style),
              );
            }).toList(),
          ),
          SizedBox(height: 16.h),

          // Bowling Style *
          Text(
            'Bowling Style *',
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w700,
              color: th.textSecondary,
            ),
          ),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: _bowlingStyles.map((style) {
              return _buildChoiceChipPill(
                th,
                label: style,
                icon: style == 'None'
                    ? Icons.block_rounded
                    : Icons.sports_baseball_outlined,
                selected: _selectedBowlingStyle == style,
                onTap: () => setState(() => _selectedBowlingStyle = style),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildChoiceChipPill(
    ThemeHelper th, {
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100.r),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryOrange.withValues(alpha: 0.14)
              : th.containerColor,
          borderRadius: BorderRadius.circular(100.r),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : th.borderColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14.sp,
              color: selected ? AppTheme.primaryOrange : th.textSecondary,
            ),
            SizedBox(width: 6.w),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5.sp,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppTheme.primaryOrange : th.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(ThemeHelper th, {required Widget child}) {
    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: th.borderColor),
        boxShadow: [
          BoxShadow(
            color: th.isDark
                ? Colors.black.withValues(alpha: 0.24)
                : const Color(0xFF1A1A2E).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildSectionTitle(ThemeHelper th, IconData icon, String title) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(6.w),
          decoration: BoxDecoration(
            color: AppTheme.primaryOrange.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9.r),
          ),
          child: Icon(icon, size: 16.sp, color: AppTheme.primaryOrange),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5.sp,
              fontWeight: FontWeight.w800,
              color: th.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(
    ThemeHelper th, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 19.sp, color: AppTheme.primaryOrange),
      filled: true,
      fillColor: th.containerColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: th.borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: th.borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: const BorderSide(color: AppTheme.primaryOrange, width: 1.6),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.r),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryOrange.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isSaving ? null : _saveProfile,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(vertical: 16.h),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
        ),
        child: _isSaving
            ? SizedBox(
                height: 20.w,
                width: 20.w,
                child: const CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Save Profile & Continue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Icon(Icons.arrow_forward_rounded, size: 19.sp),
                ],
              ),
      ),
    );
  }
}
