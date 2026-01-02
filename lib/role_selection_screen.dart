import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'god_setup_screen.dart';
import 'join_game_screen.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Dark background
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Optional: Background texture or gradient could go here
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black,
                  Colors.red[900]!.withOpacity(0.3),
                  Colors.black,
                ],
              ),
            ),
          ),

          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'CHOOSE YOUR SIDE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.0,
                    fontFamily:
                        'serif', // A more classic/mafia font style if available, default serif works
                  ),
                ),
                const SizedBox(height: 60),
                _RoleButton(
                  label: 'GOD',
                  color: const Color(0xFFFFD700), // Gold
                  icon: Icons.brightness_high,
                  onTap: () {
                    WakelockPlus.enable();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const GodSetupScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 40),
                _RoleButton(
                  label: 'CITY',
                  color: const Color(0xFFC0C0C0), // Silver/Grey
                  icon: Icons.location_city,
                  onTap: () {
                    WakelockPlus.enable();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const JoinGameScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleButton extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _RoleButton({
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 250,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.grey[900], // Dark card background
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color, width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.2),
              blurRadius: 15,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 20),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
