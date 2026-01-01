import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'services/voice_of_god_service.dart';
import 'widgets/voice_visualizer.dart';

class GodGameScreen extends StatefulWidget {
  final int mafiaCount;
  final bool hasDetective;

  const GodGameScreen({
    super.key,
    required this.mafiaCount,
    required this.hasDetective,
  });

  @override
  State<GodGameScreen> createState() => _GodGameScreenState();
}

class _GodGameScreenState extends State<GodGameScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isAudioPlaying = false;
  String _narrationText = "";

  @override
  void initState() {
    super.initState();
    _playVoiceOfGod();
  }

  @override
  void dispose() {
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
        await Future.delayed(const Duration(seconds: 3)); // Wait for 3 seconds
        if (!mounted) return;

        setState(() => _isAudioPlaying = true);
        await _audioPlayer.play(
          AssetSource(audioPath.replaceFirst('assets/', '')),
        );

        _audioPlayer.onPlayerComplete.listen((event) {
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
