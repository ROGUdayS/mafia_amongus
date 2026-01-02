import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class CityTownHallScreen extends StatefulWidget {
  final String roomCode;
  final String playerKey;

  const CityTownHallScreen({
    super.key,
    required this.roomCode,
    required this.playerKey,
  });

  @override
  State<CityTownHallScreen> createState() => _CityTownHallScreenState();
}

class _CityTownHallScreenState extends State<CityTownHallScreen> {
  bool _showRole = false;
  bool _hasRevealed = false;
  String _role = 'Loading...';
  int _countdown = 5;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetchRole();
    _listenForRoleReveal();
  }

  void _listenForRoleReveal() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/narration')
        .onValue
        .listen((event) {
          if (!mounted || _hasRevealed) return;

          final text = event.snapshot.value?.toString() ?? '';
          if (text.contains("Your role is now shown on your screens")) {
            setState(() {
              _showRole = true;
              _hasRevealed = true;
            });
            _startTimer();
          }
        });
  }

  Future<void> _fetchRole() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/players/${widget.playerKey}')
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map;
        setState(() {
          _role = data['role']?.toString().toUpperCase() ?? 'VILLAGER';
          _role = data['role']?.toString().toUpperCase() ?? 'VILLAGER';
        });
        // Removed _startTimer() from here, now triggered by listener
      }
    } catch (e) {
      debugPrint('Error fetching role: $e');
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (_countdown > 0) {
          _countdown--;
        } else {
          _showRole = false;
          _timer?.cancel();
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Color _getRoleColor() {
    switch (_role) {
      case 'MAFIA':
        return Colors.red;
      case 'DETECTIVE':
        return Colors.blue;
      case 'DOCTOR':
        return Colors.green;
      default:
        return const Color(0xFFFFD700); // Gold for villagers
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'CITY TOWN HALL',
          style: TextStyle(
            color: Color(0xFFC0C0C0),
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC0C0C0)),
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_showRole) ...[
              const Text(
                'YOUR ROLE IS',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 18,
                  letterSpacing: 2,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                child: Text(
                  _role,
                  key: ValueKey<String>(_role),
                  style: TextStyle(
                    color: _getRoleColor(),
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 40),
              Text(
                'Hiding in $_countdown...',
                style: const TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ] else ...[
              Expanded(
                child: StreamBuilder<DatabaseEvent>(
                  stream: FirebaseDatabase.instance
                      .ref('sessions/${widget.roomCode}/narration')
                      .onValue,
                  builder: (context, snapshot) {
                    if (snapshot.hasData &&
                        snapshot.data!.snapshot.value != null) {
                      final narration = snapshot.data!.snapshot.value
                          .toString();
                      return Center(
                        child: SingleChildScrollView(
                          child: Text(
                            narration,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              height: 1.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      );
                    }
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.nightlight_round,
                          size: 80,
                          color: Colors.white54,
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          'WAITING FOR GOD...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
