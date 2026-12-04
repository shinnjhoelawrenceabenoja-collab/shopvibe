import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const _ink = Color(0xFF18212F);
const _purple = Color(0xFF7257E8);
const _inputDark = Color(0xFF17191C);
const _pink = Color(0xFFF08FA8);

void main() {
  runApp(const ShopVibeApp());
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.detail);

  final int statusCode;
  final dynamic detail;

  String get message {
    if (detail is String) return detail as String;
    if (detail is Map) {
      final map = detail as Map;
      return (map['message'] ?? map['code'] ?? 'Request failed').toString();
    }
    if (detail is List) {
      return detail
          .map((item) => item is Map ? item['msg'] : item)
          .join('\n');
    }
    return 'Request failed. Please try again.';
  }

  Map? get details => detail is Map ? detail as Map : null;
}

class ApiService {
  ApiService({http.Client? client})
      : _client = client ?? http.Client();

  static const baseUrl = 'http://localhost:8000';
  final http.Client _client;

  Future<Map<String, dynamic>> checkUsername(String username) async {
    final uri = Uri.parse('$baseUrl/auth/check-username')
        .replace(queryParameters: {'username': username});
    return _request('GET', uri);
  }

  Future<Map<String, dynamic>> register(Map<String, dynamic> body) {
    return _request(
      'POST',
      Uri.parse('$baseUrl/auth/register'),
      body: body,
    );
  }

  Future<Map<String, dynamic>> login(String username, String password) {
    return _request(
      'POST',
      Uri.parse('$baseUrl/auth/login'),
      body: {'username': username, 'password': password},
    );
  }

  Future<Map<String, dynamic>> verify(
    String purpose,
    String target,
    String code,
  ) {
    final path = purpose == 'register'
        ? '/auth/register/verify'
        : '/auth/login/verify';
    return _request(
      'POST',
      Uri.parse('$baseUrl$path'),
      body: {'target': target, 'code': code},
    );
  }

  Future<Map<String, dynamic>> resend(String purpose, String target) {
    return _request(
      'POST',
      Uri.parse('$baseUrl/auth/resend'),
      body: {'purpose': purpose, 'target': target},
    );
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    late final http.Response response;
    try {
      if (method == 'GET') {
        response = await _client.get(uri);
      } else {
        response = await _client.post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );
      }
    } on http.ClientException {
      throw const ApiException(
        0,
        'Could not reach the ShopVibe API. Confirm the backend is running at '
            'http://localhost:8000.',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = {'detail': 'The API returned an unreadable response.'};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        decoded is Map ? decoded['detail'] : 'Request failed.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException(0, 'The API response was not a JSON object.');
    }
    return decoded;
  }
}

class ShopVibeApp extends StatelessWidget {
  const ShopVibeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShopVibe',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _purple,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFEEC1CC),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8F8FC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE7E6EF)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _purple, width: 1.5),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        ),
      ),
      home: const AuthPortal(),
    );
  }
}

class AuthPortal extends StatefulWidget {
  const AuthPortal({super.key});

  @override
  State<AuthPortal> createState() => _AuthPortalState();
}

class _AuthPortalState extends State<AuthPortal> {
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _idNumber = TextEditingController();
  final _firstName = TextEditingController();
  final _middleName = TextEditingController();
  final _familyName = TextEditingController();
  final _nameExtension = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _deliveryNotes = TextEditingController();
  final _street = TextEditingController();
  final _barangay = TextEditingController();
  final _city = TextEditingController();
  final _province = TextEditingController();
  final _country = TextEditingController(text: 'Philippines');
  final _zipCode = TextEditingController();
  final _answer1 = TextEditingController();
  final _answer2 = TextEditingController();
  final _answer3 = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  bool _privacyConsent = false;
  bool _showPassword = false;
  bool? _usernameAvailable;
  String? _usernameCheckMessage;
  String? _error;
  String _shopperTier = 'Regular Shopper';
  DateTime? _birthdate;
  DateTime? _deliveryDate;
  Timer? _usernameDebounce;
  Timer? _lockoutTimer;
  Timer? _testimonialTimer;
  int _lockoutSeconds = 0;
  int _usernameRequestId = 0;
  int _testimonialIndex = 0;

  @override
  void initState() {
    super.initState();
    _username.addListener(_scheduleUsernameCheck);
    _testimonialTimer =
        Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        setState(
          () => _testimonialIndex = (_testimonialIndex + 1) % 3,
        );
      }
    });
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _lockoutTimer?.cancel();
    _testimonialTimer?.cancel();
    for (final controller in [
      _username,
      _password,
      _idNumber,
      _firstName,
      _middleName,
      _familyName,
      _nameExtension,
      _mobile,
      _email,
      _deliveryNotes,
      _street,
      _barangay,
      _city,
      _province,
      _country,
      _zipCode,
      _answer1,
      _answer2,
      _answer3,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _scheduleUsernameCheck() {
    _usernameDebounce?.cancel();
    final username = _username.text.trim();
    if (!_isRegister || username.isEmpty) {
      setState(() {
        _usernameAvailable = null;
        _usernameCheckMessage = null;
      });
      return;
    }
    final requestId = ++_usernameRequestId;
    setState(() {
      _usernameAvailable = null;
      _usernameCheckMessage = 'Checking availability…';
    });
    _usernameDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await _api.checkUsername(username);
        if (!mounted || requestId != _usernameRequestId) return;
        setState(() {
          _usernameAvailable = result['available'] == true;
          _usernameCheckMessage = result['message']?.toString();
        });
      } on ApiException catch (error) {
        if (!mounted || requestId != _usernameRequestId) return;
        setState(() {
          _usernameCheckMessage = error.message;
        });
      }
    });
  }

  String? _required(String? value, String label) {
    if (value == null || value.trim().isEmpty) return '$label is required.';
    return null;
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate({required bool birthdate}) async {
    final initial = birthdate
        ? _birthdate ?? DateTime(2000, 1, 1)
        : _deliveryDate ?? DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: birthdate ? DateTime(1900) : DateTime.now(),
      lastDate: birthdate ? DateTime.now() : DateTime.now().add(
        const Duration(days: 365 * 2),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (birthdate) {
        _birthdate = selected;
      } else {
        _deliveryDate = selected;
      }
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_isRegister) {
      if (_birthdate == null || _deliveryDate == null) {
        setState(() => _error = 'Choose your birthdate and preferred delivery date.');
        return;
      }
      if (!_privacyConsent) {
        setState(() => _error = 'Consent to the RA 10173 privacy notice is required.');
        return;
      }
      if (_usernameAvailable == false) {
        setState(() => _error = 'Choose a username that is available.');
        return;
      }
    } else if (_lockoutSeconds > 0) {
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = _isRegister
          ? await _api.register({
              'id_number': _idNumber.text.trim(),
              'first_name': _firstName.text.trim(),
              'middle_name': _middleName.text.trim().isEmpty
                  ? null
                  : _middleName.text.trim(),
              'family_name': _familyName.text.trim(),
              'name_extension': _nameExtension.text.trim().isEmpty
                  ? null
                  : _nameExtension.text.trim(),
              'birthdate': _dateString(_birthdate!),
              'mobile_number': _mobile.text.trim(),
              'shopper_tier': _shopperTier,
              'preferred_delivery_date': _dateString(_deliveryDate!),
              'delivery_notes': _deliveryNotes.text.trim().isEmpty
                  ? null
                  : _deliveryNotes.text.trim(),
              'email': _email.text.trim(),
              'username': _username.text.trim(),
              'password': _password.text,
              'address': {
                'purok_street': _street.text.trim(),
                'barangay': _barangay.text.trim(),
                'municipality_city': _city.text.trim(),
                'province': _province.text.trim(),
                'country': _country.text.trim(),
                'zip_code': _zipCode.text.trim(),
              },
              'security_answers': [
                _answer1.text.trim(),
                _answer2.text.trim(),
                _answer3.text.trim(),
              ],
              'privacy_consent': _privacyConsent,
            })
          : await _api.login(_username.text.trim(), _password.text);

      if (!mounted) return;
      final target = _isRegister ? _email.text.trim() : _username.text.trim();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OtpField(
            api: _api,
            purpose: _isRegister ? 'register' : 'login',
            target: target,
            maskedEmail: result['masked_email']?.toString() ?? '',
            retryAfterSeconds:
                (result['retry_after_seconds'] as num?)?.toInt() ?? 60,
            expiresInMinutes:
                (result['expires_in_minutes'] as num?)?.toInt() ?? 4,
            devCode: result['dev_code']?.toString(),
            username: _username.text.trim(),
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (!_isRegister && error.statusCode == 423) {
        final seconds =
            (error.details?['retry_after_seconds'] as num?)?.toInt() ?? 0;
        _startLockout(seconds);
      } else {
        setState(() => _error = error.message);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startLockout(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutSeconds = seconds;
      _error = seconds > 0
          ? 'Too many attempts. Try again in ${_formatDuration(seconds)}.'
          : 'Your account is temporarily locked.';
    });
    if (seconds <= 0) return;
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _lockoutSeconds = (_lockoutSeconds - 1).clamp(0, 100000).toInt();
        _error = _lockoutSeconds == 0
            ? null
            : 'Too many attempts. Try again in ${_formatDuration(_lockoutSeconds)}.';
      });
      if (_lockoutSeconds == 0) timer.cancel();
    });
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return minutes > 0
        ? '${minutes}m ${remainder}s'
        : '${remainder}s';
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    bool obscure = false,
    int maxLines = 1,
    Widget? suffixIcon,
    String? helperText,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscure,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: _inputDark,
        labelStyle: const TextStyle(color: Colors.white70),
        helperStyle: const TextStyle(color: Colors.white54),
        suffixIconColor: Colors.white54,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: _pink),
        ),
        floatingLabelBehavior: FloatingLabelBehavior.never,
      ),
      style: const TextStyle(color: Colors.white),
    );
  }

  Widget _sectionTitle(String title, [String? subtitle]) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dateButton({
    required String label,
    required DateTime? value,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.calendar_month_outlined),
      label: Text(
        value == null ? label : '$label: ${_dateString(value)}',
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        alignment: Alignment.centerLeft,
        side: const BorderSide(color: Color(0xFFE7E6EF)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Widget _registrationFields() {
    final usernameMessage = _usernameCheckMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Personal information'),
        _field(_idNumber, 'Student ID (xxxx-xxxx)',
            validator: (value) => RegExp(r'^\d{4}-\d{4}$').hasMatch(value ?? '')
                ? null
                : 'Enter an ID in xxxx-xxxx format.'),
        const SizedBox(height: 12),
        _field(_firstName, 'First name',
            validator: (value) => _required(value, 'First name')),
        const SizedBox(height: 12),
        _field(_middleName, 'Middle name (optional)'),
        const SizedBox(height: 12),
        _field(_familyName, 'Family name',
            validator: (value) => _required(value, 'Family name')),
        const SizedBox(height: 12),
        _field(_nameExtension, 'Name extension (optional)'),
        const SizedBox(height: 12),
        _dateButton(
          label: 'Birthdate',
          value: _birthdate,
          onPressed: () => _pickDate(birthdate: true),
        ),
        const SizedBox(height: 12),
        _field(
          _mobile,
          'Mobile number',
          keyboardType: TextInputType.phone,
          validator: (value) => (value?.trim().length ?? 0) >= 7
              ? null
              : 'Enter a valid mobile number.',
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _shopperTier,
          decoration: const InputDecoration(labelText: 'Shopper tier'),
          items: const [
            DropdownMenuItem(
              value: 'Regular Shopper',
              child: Text('Regular Shopper'),
            ),
            DropdownMenuItem(value: 'VIP Member', child: Text('VIP Member')),
            DropdownMenuItem(
              value: 'Wholesale Buyer',
              child: Text('Wholesale Buyer'),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _shopperTier = value);
          },
        ),
        const SizedBox(height: 12),
        _dateButton(
          label: 'Preferred delivery date',
          value: _deliveryDate,
          onPressed: () => _pickDate(birthdate: false),
        ),
        const SizedBox(height: 12),
        _field(_deliveryNotes, 'Delivery notes (optional)', maxLines: 2),
        _sectionTitle('Delivery address'),
        _field(_street, 'Purok / street',
            validator: (value) => _required(value, 'Purok / street')),
        const SizedBox(height: 12),
        _field(_barangay, 'Barangay',
            validator: (value) => _required(value, 'Barangay')),
        const SizedBox(height: 12),
        _field(_city, 'Municipality / city',
            validator: (value) => _required(value, 'Municipality / city')),
        const SizedBox(height: 12),
        _field(_province, 'Province',
            validator: (value) => _required(value, 'Province')),
        const SizedBox(height: 12),
        _field(_country, 'Country',
            validator: (value) => _required(value, 'Country')),
        const SizedBox(height: 12),
        _field(
          _zipCode,
          'ZIP code (4 digits)',
          keyboardType: TextInputType.number,
          validator: (value) => RegExp(r'^\d{4}$').hasMatch(value ?? '')
              ? null
              : 'Enter a 4-digit ZIP code.',
        ),
        _sectionTitle('Account details'),
        _field(
          _email,
          'Email address',
          keyboardType: TextInputType.emailAddress,
          validator: (value) => value != null &&
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())
              ? null
              : 'Enter a valid email address.',
        ),
        const SizedBox(height: 12),
        _field(
          _username,
          'Username',
          validator: (value) => _required(value, 'Username'),
          helperText: usernameMessage,
          suffixIcon: _usernameAvailable == null
              ? null
              : Icon(
                  _usernameAvailable! ? Icons.check_circle : Icons.cancel,
                  color: _usernameAvailable! ? Colors.green : Colors.red,
                ),
        ),
        const SizedBox(height: 12),
        _passwordField(),
        _sectionTitle('Security answers', 'Answers are stored as bcrypt hashes.'),
        _field(_answer1, 'Answer to security question 1',
            validator: (value) => _required(value, 'Answer 1')),
        const SizedBox(height: 12),
        _field(_answer2, 'Answer to security question 2',
            validator: (value) => _required(value, 'Answer 2')),
        const SizedBox(height: 12),
        _field(_answer3, 'Answer to security question 3',
            validator: (value) => _required(value, 'Answer 3')),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _privacyConsent,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'I consent to the collection and processing of my information under RA 10173.',
            style: TextStyle(fontSize: 13),
          ),
          onChanged: (value) =>
              setState(() => _privacyConsent = value ?? false),
        ),
      ],
    );
  }

  Widget _passwordField() {
    return _field(
      _password,
      'Password',
      validator: (value) => (value?.length ?? 0) >= 11
          ? null
          : 'Password must be at least 11 characters.',
      obscure: !_showPassword,
      suffixIcon: IconButton(
        tooltip: _showPassword ? 'Hide password' : 'Show password',
        icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
        onPressed: () => setState(() => _showPassword = !_showPassword),
      ),
    );
  }

  Future<void> _setMode(bool register) async {
    _usernameDebounce?.cancel();
    _lockoutTimer?.cancel();
    setState(() {
      _isRegister = register;
      _error = null;
      _usernameAvailable = null;
      _usernameCheckMessage = null;
      _lockoutSeconds = 0;
    });
    if (register && _username.text.isNotEmpty) _scheduleUsernameCheck();
  }

  Widget _brandHeader() {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.shopping_bag_outlined,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'ShopVibe',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }

  Widget _modeToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _setMode(false),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: !_isRegister
                      ? Colors.white.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Log in',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: !_isRegister ? Colors.white : Colors.white54,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _setMode(true),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _isRegister
                      ? Colors.white.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Register',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _isRegister ? Colors.white : Colors.white54,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _submitButton() {
    return FilledButton(
      onPressed: _loading || _lockoutSeconds > 0 ? null : _submit,
      style: FilledButton.styleFrom(
        backgroundColor: _pink,
        foregroundColor: _ink,
        disabledBackgroundColor: Colors.white24,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
        ),
      ),
      child: _loading
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _ink,
              ),
            )
          : Text(
              _lockoutSeconds > 0
                  ? 'Try again in ${_formatDuration(_lockoutSeconds)}'
                  : _isRegister
                      ? 'Create account'
                      : 'Sign in',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
    );
  }

  Widget _testimonialPanel() {
    final testimonials = [
      (
        'What shoppers say.',
        '"ShopVibe made account security simple and registration fast."',
        'ShopVibe Member',
        'Verified shopper',
      ),
      (
        'Safe, clear, secure.',
        '"My information is protected and every login is easy to verify."',
        'Privacy First',
        'ShopVibe customer',
      ),
      (
        'Shopping made simple.',
        '"Secure checkout starts with confidence in your account."',
        'Secure Shopping',
        'ShopVibe community',
      ),
    ];
    final item = testimonials[_testimonialIndex];
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 24, 24, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF090817),
            Color(0xFF17182F),
            Color(0xFF26499A),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            bottom: -50,
            child: Transform.rotate(
              angle: -0.15,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 28,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(38, 42, 38, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '“',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 46,
                    height: 0.8,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 650),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.08, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Column(
                    key: ValueKey(_testimonialIndex),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        item.$2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        item.$3,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$4,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    _roundArrow(Icons.arrow_back),
                    const SizedBox(width: 10),
                    _roundArrow(Icons.arrow_forward),
                    const Spacer(),
                    for (var i = 0; i < 3; i++) ...[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: i == _testimonialIndex ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _testimonialIndex
                              ? _pink
                              : Colors.white38,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundArrow(IconData icon) {
    return InkWell(
      onTap: () {
        setState(() {
          _testimonialIndex = icon == Icons.arrow_back
              ? (_testimonialIndex - 1) % 3
              : (_testimonialIndex + 1) % 3;
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFCFA6CC),
                    Color(0xFFE8A1B5),
                    Color(0xFFF0BBA8),
                  ],
                ),
              ),
            ),
          ),
          const _FloatingOrb(
            top: -90,
            left: -100,
            size: 250,
            color: Color(0x33FFFFFF),
          ),
          const _FloatingOrb(
            right: -60,
            bottom: -100,
            size: 260,
            color: Color(0x22FFFFFF),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 820;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      constraints: BoxConstraints(
                        maxWidth: compact ? 620 : 1120,
                      ),
                      height: compact
                          ? (_isRegister ? 820 : 680)
                          : (_isRegister ? 760 : 650),
                      decoration: BoxDecoration(
                        color: const Color(0xFF75666A).withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(34),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF55334E).withValues(alpha: 0.22),
                            blurRadius: 45,
                            offset: const Offset(0, 20),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(34),
                        child: Row(
                          children: [
                            Expanded(
                              flex: compact ? 1 : 54,
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF705269),
                                      Color(0xFF9A6B73),
                                    ],
                                  ),
                                ),
                                child: Form(
                                  key: _formKey,
                                  child: SingleChildScrollView(
                                    padding: EdgeInsets.fromLTRB(
                                      compact ? 28 : 56,
                                      32,
                                      compact ? 28 : 56,
                                      30,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 450),
                                      transitionBuilder: (child, animation) =>
                                          FadeTransition(
                                        opacity: animation,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0.04, 0),
                                            end: Offset.zero,
                                          ).animate(animation),
                                          child: child,
                                        ),
                                      ),
                                      child: _isRegister
                                          ? Column(
                                              key: const ValueKey('register'),
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _brandHeader(),
                                                const SizedBox(height: 18),
                                                _modeToggle(),
                                                const SizedBox(height: 16),
                                                _registrationFields(),
                                                if (_error != null) ...[
                                                  const SizedBox(height: 14),
                                                  _ErrorBanner(message: _error!),
                                                ],
                                                const SizedBox(height: 18),
                                                _submitButton(),
                                              ],
                                            )
                                          : Column(
                                              key: const ValueKey('login'),
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _brandHeader(),
                                                const SizedBox(height: 34),
                                                const Text(
                                                  'Welcome back',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 30,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                const Text(
                                                  'Please enter your account details',
                                                  style: TextStyle(
                                                    color: Colors.white70,
                                                  ),
                                                ),
                                                const SizedBox(height: 28),
                                                _modeToggle(),
                                                const SizedBox(height: 18),
                                                _field(
                                                  _username,
                                                  'Email or Username',
                                                  validator: (value) =>
                                                      _required(value, 'Username'),
                                                ),
                                                const SizedBox(height: 14),
                                                _passwordField(),
                                                const SizedBox(height: 12),
                                                Row(
                                                  children: [
                                                    const Expanded(
                                                      child: Text(
                                                        'Keep me logged in',
                                                        style: TextStyle(
                                                          color: Colors.white70,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ),
                                                    TextButton(
                                                      onPressed: () {},
                                                      child: const Text(
                                                        'Forgot Password',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          decoration:
                                                              TextDecoration.underline,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (_error != null) ...[
                                                  const SizedBox(height: 10),
                                                  _ErrorBanner(message: _error!),
                                                ],
                                                const SizedBox(height: 14),
                                                _submitButton(),
                                                const SizedBox(height: 24),
                                                const Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    _SocialButton(
                                                      label: 'G',
                                                      color: Color(0xFF4285F4),
                                                    ),
                                                    SizedBox(width: 12),
                                                    _SocialButton(
                                                      label: 'GH',
                                                      color: Color(0xFF24292F),
                                                    ),
                                                    SizedBox(width: 12),
                                                    _SocialButton(
                                                      label: 'f',
                                                      color: Color(0xFF1877F2),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (!compact)
                              Expanded(
                                flex: 46,
                                child: _testimonialPanel(),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OtpField extends StatefulWidget {
  const OtpField({
    required this.api,
    required this.purpose,
    required this.target,
    required this.maskedEmail,
    required this.retryAfterSeconds,
    required this.expiresInMinutes,
    required this.username,
    this.devCode,
    super.key,
  });

  final ApiService api;
  final String purpose;
  final String target;
  final String maskedEmail;
  final int retryAfterSeconds;
  final int expiresInMinutes;
  final String username;
  final String? devCode;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  final _controllers =
      List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());
  Timer? _resendTimer;
  int _resendSeconds = 0;
  bool _loading = false;
  bool _resending = false;
  bool _submitted = false;
  String? _error;
  String? _devCode;

  @override
  void initState() {
    super.initState();
    _devCode = widget.devCode;
    _startResendCountdown(widget.retryAfterSeconds);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _startResendCountdown(int seconds) {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = seconds.clamp(0, 900));
    if (_resendSeconds == 0) return;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(
        () => _resendSeconds = (_resendSeconds - 1).clamp(0, 900).toInt(),
      );
      if (_resendSeconds == 0) timer.cancel();
    });
  }

  String get _code => _controllers.map((controller) => controller.text).join();

  void _onDigitChanged(int index, String value) {
    if (value.length > 1) {
      final digits = value.replaceAll(RegExp(r'\D'), '');
      for (var i = 0; i < 6; i++) {
        _controllers[i].text = i < digits.length ? digits[i] : '';
      }
      _focusNodes[(digits.length.clamp(1, 6) - 1)].requestFocus();
      if (digits.length >= 6) _verify();
      setState(() => _error = null);
      return;
    }
    if (value.isNotEmpty && index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
    setState(() => _error = null);
    if (_code.length == 6) _verify();
  }

  Future<void> _verify() async {
    if (_loading || _submitted || _code.length != 6) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tokens = await widget.api.verify(widget.purpose, widget.target, _code);
      if (!mounted) return;
      _submitted = true;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AuthenticatedHome(
            username: widget.username,
            accessToken: tokens['access_token']?.toString() ?? '',
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      final remaining = error.details?['remaining_attempts'];
      setState(() {
        _error = remaining is num
            ? (remaining > 0
                ? 'Incorrect code. $remaining attempt(s) remaining.'
                : 'No attempts remain. Request a new code.')
            : error.message;
      });
      if (error.details?['code'] == 'OTP_CANCELLED' ||
          error.details?['code'] == 'OTP_EXPIRED' ||
          remaining == 0) {
        _startResendCountdown(0);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (_resending || _resendSeconds > 0) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final result = await widget.api.resend(widget.purpose, widget.target);
      if (!mounted) return;
      _devCode = result['dev_code']?.toString();
      _startResendCountdown(
        (result['retry_after_seconds'] as num?)?.toInt() ?? 60,
      );
      for (final controller in _controllers) {
        controller.clear();
      }
      _focusNodes.first.requestFocus();
    } on ApiException catch (error) {
      if (!mounted) return;
      final retry = error.details?['retry_after_seconds'];
      if (retry is num) _startResendCountdown(retry.toInt());
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.mark_email_read_outlined,
                          color: _purple, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'Verify your email',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Enter the 6-digit code sent to '
                        '${widget.maskedEmail.isEmpty ? widget.target : widget.maskedEmail}.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 28),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(6, (index) {
                          return SizedBox(
                            width: 48,
                            child: TextField(
                              controller: _controllers[index],
                              focusNode: _focusNodes[index],
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: const InputDecoration(
                                counterText: '',
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 14),
                              ),
                              onChanged: (value) =>
                                  _onDigitChanged(index, value),
                            ),
                          );
                        }),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _ErrorBanner(message: _error!),
                      ],
                      if (_devCode != null) ...[
                        const SizedBox(height: 14),
                        SelectableText(
                          'Development OTP: $_devCode',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.deepOrange,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _loading ? null : _verify,
                        style: FilledButton.styleFrom(
                          backgroundColor: _purple,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Verify code'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed:
                            _resending || _resendSeconds > 0 ? null : _resend,
                        child: Text(
                          _resending
                              ? 'Sending…'
                              : _resendSeconds > 0
                                  ? 'Resend code in ${_resendSeconds}s'
                                  : 'Resend code',
                        ),
                      ),
                      Text(
                        'Code expires in ${widget.expiresInMinutes} minutes.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.black45,
                          fontSize: 12,
                        ),
                      ),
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
}

class _FloatingOrb extends StatelessWidget {
  const _FloatingOrb({
    this.top,
    this.left,
    this.right,
    this.bottom,
    required this.size,
    required this.color,
  });

  final double? top;
  final double? left;
  final double? right;
  final double? bottom;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.8, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.elasticOut,
      builder: (context, value, child) =>
          Transform.scale(scale: value, child: child),
      child: Container(
        width: 46,
        height: 46,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: label == 'GH' ? 10 : 18,
          ),
        ),
      ),
    );
  }
}

class AuthenticatedHome extends StatelessWidget {
  const AuthenticatedHome({
    required this.username,
    required this.accessToken,
    super.key,
  });

  final String username;
  final String accessToken;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ShopVibe'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const AuthPortal()),
              (_) => false,
            ),
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_user, color: _purple, size: 64),
              const SizedBox(height: 16),
              Text(
                'Welcome, $username!',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text('Your account has been verified successfully.'),
              const SizedBox(height: 18),
              if (accessToken.isNotEmpty)
                const Text(
                  'You are signed in with a valid ShopVibe access token.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFF9F2626)),
      ),
    );
  }
}
