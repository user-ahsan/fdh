import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';

class LoginScreen extends HookConsumerWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();
    final isLoading = useState(false);
    final errorMessage = useState<String?>(null);
    final isSignUp = useState(false);

    final authService = ref.read(authServiceProvider);

    Future<void> _handleAuth() async {
      print('🔐 [LOGIN] Authentication attempt started');
      print('📧 [LOGIN] Email: ${emailController.text}');
      print('🔑 [LOGIN] Mode: ${isSignUp.value ? 'SIGN_UP' : 'SIGN_IN'}');

      if (emailController.text.isEmpty || passwordController.text.isEmpty) {
        print('❌ [LOGIN] Validation failed: Empty fields');
        errorMessage.value = 'Please fill in all fields';
        return;
      }

      isLoading.value = true;
      errorMessage.value = null;
      print('⏳ [LOGIN] Starting authentication process...');

      try {
        if (isSignUp.value) {
          print('📝 [LOGIN] Attempting sign up...');
          await authService.signUpWithEmail(
            email: emailController.text.trim(),
            password: passwordController.text,
          );
          print('✅ [LOGIN] Sign up successful');
        } else {
          print('🔑 [LOGIN] Attempting sign in...');
          await authService.signInWithEmail(
            email: emailController.text.trim(),
            password: passwordController.text,
          );
          print('✅ [LOGIN] Sign in successful');
        }
      } catch (e) {
        print('❌ [LOGIN] Authentication failed: $e');
        errorMessage.value = e.toString();
      } finally {
        isLoading.value = false;
        print('🏁 [LOGIN] Authentication process completed');
      }
    }

    Future<void> _handleMagicLink() async {
      print('🔗 [LOGIN] Magic link authentication started');
      print('📧 [LOGIN] Email: ${emailController.text}');

      if (emailController.text.isEmpty) {
        print('❌ [LOGIN] Magic link validation failed: Empty email');
        errorMessage.value = 'Please enter your email address';
        return;
      }

      isLoading.value = true;
      errorMessage.value = null;
      print('⏳ [LOGIN] Sending magic link...');

      try {
        await authService.signInWithMagicLink(emailController.text.trim());
        print('✅ [LOGIN] Magic link sent successfully');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Magic link sent! Check your email.'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        print('❌ [LOGIN] Magic link failed: $e');
        errorMessage.value = e.toString();
      } finally {
        isLoading.value = false;
        print('🏁 [LOGIN] Magic link process completed');
      }
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  MediaQuery.of(context).size.height -
                  MediaQuery.of(context).padding.top -
                  MediaQuery.of(context).padding.bottom -
                  48,
            ),
            child: IntrinsicHeight(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.store, size: 80, color: Colors.blue),
                  const SizedBox(height: 32),
                  Text(
                    'DulhaHouse',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Order Management System',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 48),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(Icons.lock),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (errorMessage.value != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.red[50],
                        border: Border.all(color: Colors.red[200]!),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        errorMessage.value!,
                        style: TextStyle(color: Colors.red[700]),
                      ),
                    ),
                  ElevatedButton(
                    onPressed: isLoading.value ? null : _handleAuth,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: isLoading.value
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(isSignUp.value ? 'Sign Up' : 'Sign In'),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _handleMagicLink,
                    child: const Text('Send Magic Link'),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () {
                      isSignUp.value = !isSignUp.value;
                      errorMessage.value = null;
                    },
                    child: Text(
                      isSignUp.value
                          ? 'Already have an account? Sign In'
                          : 'Don\'t have an account? Sign Up',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
