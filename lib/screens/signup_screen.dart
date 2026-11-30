import 'package:flutter/material.dart';

import '../services/account_service.dart';
import '../utils/validators.dart';
import '../widgets/auth_header.dart';
import 'home_screen.dart';
import 'login_screen.dart';

// The registration screen. The name is used by the assistant too.
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _repeatController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _repeatController.dispose();
    super.dispose();
  }

  Future<void> _onSignUpPressed() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _loading = true);
    try {
      await signUp(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const HomeScreen()),
      );
    } on AccountException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Something went wrong. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  Widget _visibilityButton() {
    return IconButton(
      onPressed: () {
        setState(() => _isPasswordVisible = !_isPasswordVisible);
      },
      icon: Icon(
        _isPasswordVisible ? Icons.visibility_off : Icons.visibility,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthHeader(isSignUp: true, onSwitch: _goToLogin),
                const SizedBox(height: 32),
                Text(
                  'Create an account',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your tasks and settings are kept on this phone',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                ),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  maxLength: maxNameLength,
                  decoration: const InputDecoration(
                    labelText: 'name',
                    counterText: '',
                  ),
                  validator: checkName,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  maxLength: maxEmailLength,
                  decoration: const InputDecoration(
                    labelText: 'email',
                    counterText: '',
                  ),
                  validator: checkEmail,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _passwordController,
                  obscureText: !_isPasswordVisible,
                  maxLength: maxPasswordLength,
                  decoration: InputDecoration(
                    labelText: 'password',
                    helperText: 'At least $minPasswordLength characters',
                    counterText: '',
                    suffixIcon: _visibilityButton(),
                  ),
                  validator: checkNewPassword,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _repeatController,
                  obscureText: !_isPasswordVisible,
                  maxLength: maxPasswordLength,
                  decoration: const InputDecoration(
                    labelText: 'repeat password',
                    counterText: '',
                  ),
                  validator: (value) => value != _passwordController.text
                      ? 'The passwords are not the same'
                      : null,
                  onFieldSubmitted: (_) => _onSignUpPressed(),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 20),
                  AuthError(message: _errorMessage!),
                ],
                const SizedBox(height: 28),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _loading ? null : _onSignUpPressed,
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Create account'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.grey),
                  onPressed: _goToLogin,
                  child: const Text('Already have an account? Log in'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
