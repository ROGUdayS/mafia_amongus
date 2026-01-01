import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'services/voice_of_god_service.dart';

import 'widgets/voice_visualizer.dart';
import 'lobby_screen.dart';

class GodGameScreen extends StatefulWidget {
  final int mafiaCount;
  final bool hasDetective;
  final String roomCode;

  const GodGameScreen({
    super.key,
    required this.mafiaCount,
    required this.hasDetective,
    required this.roomCode,
  });

  @override
  State<GodGameScreen> createState() => _GodGameScreenState();
}

class _GodGameScreenState extends State<GodGameScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription? _audioSubscription;
  bool _isAudioPlaying = false;
  String _narrationText = "";

  @override
  void initState() {
    super.initState();
    _playVoiceOfGod();
  }

  @override
  void dispose() {
    _audioSubscription?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playVoiceOfGod() async {
    final narrationData = VoiceOfGodService.getNarration(
      widget.mafiaCount,
      widget.hasDetective,
    );
    setState(() {
      _narrationText = narrationData['text'];
    });

    final String audioPath = narrationData['audio'];

    if (audioPath.isNotEmpty) {
      try {
        // Pre-load the source
        await _audioPlayer.setSource(
          AssetSource(audioPath.replaceFirst('assets/', '')),
        );

        await Future.delayed(const Duration(seconds: 3)); // Wait for 3 seconds
        if (!mounted) return;

        setState(() => _isAudioPlaying = true);

        // Start playing
        await _audioPlayer.resume();

        _audioSubscription = _audioPlayer.onPlayerComplete.listen((event) {
          if (mounted) {
            setState(() => _isAudioPlaying = false);
          }
        });
      } catch (e) {
        debugPrint("Error playing audio: $e");
        if (mounted) {
          setState(() => _isAudioPlaying = false);
        }
      }
    }
  }

  void _onEndSession() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text(
          'End Session?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Return to the lobby? The game will stop.',
          style: TextStyle(color: Colors.grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              await _clearSession();
              // Reset status to waiting
              FirebaseDatabase.instance
                  .ref('sessions/${widget.roomCode}')
                  .update({'status': 'waiting'});

              Navigator.pop(context); // Close dialog
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) => LobbyScreen(
                    isHost: true,
                    roomCode: widget.roomCode,
                    mafiaCount: widget.mafiaCount,
                    hasDetective: widget.hasDetective,
                  ),
                ),
              );
            },
            child: const Text(
              'END SESSION',
              style: TextStyle(
                color: Color(0xFFB71C1C),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_room_code');
    await prefs.remove('session_role');
    await prefs.remove('session_player_name');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          "GOD MODE",
          style: TextStyle(
            color: Color(0xFFFFD700),
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
        automaticallyImplyLeading: false, // Prevent going back easily
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'End Session',
            onPressed: _onEndSession,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const Spacer(),
            const Text(
              "THE GOD SPEAKS",
              style: TextStyle(
                color: Color(0xFFFFD700),
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 40),
            VoiceVisualizer(isPlaying: _isAudioPlaying),
            const SizedBox(height: 40),
            Text(
              _narrationText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                height: 1.5,
                fontStyle: FontStyle.italic,
              ),
            ),
            const Spacer(),
            // Placeholder for future God controls
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[900],
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey[800]!),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.gamepad, color: Colors.grey),
                  SizedBox(width: 10),
                  Text(
                    "Game in Progress...",
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
