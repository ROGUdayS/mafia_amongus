import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'main.dart';
import 'role_selection_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigateToHome();
  }

  Future<void> _navigateToHome() async {
    // Add a delay to simulate loading or let the animation play
    await Future.delayed(const Duration(seconds: 4));

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => const RoleSelectionScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Mafia theme usually works well with dark mode
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Logo
          Center(
            child: Opacity(
              opacity: 0.3, // Subtle background
              child: Image.asset(
                'assets/images/logo.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
          // Lottie Animation
          Center(
            child: Lottie.asset(
              'assets/animations/mafia.json',
              width: 300,
              height: 300,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                debugPrint('Lottie Error: $error');
                return Center(
                  child: Text(
                    'Failed to load animation:\n$error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
