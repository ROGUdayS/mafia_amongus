import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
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
    WakelockPlus.enable();
    _startOpeningSequence();
  }

  @override
  void dispose() {
    _clearSession(); // Remove session on exit
    _audioPlayer.dispose();
    _audioSubscription?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _startOpeningSequence() async {
    // 1. Scenario Intro Phase
    final narrationData = VoiceOfGodService.getNarration(
      widget.mafiaCount,
      widget.hasDetective,
    );

    await _playNarrationStep(
      text: narrationData['text'],
      audioPath: narrationData['audio'],
      initialDelay: const Duration(seconds: 1),
    );

    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 2));

    // 2. Role Reveal Phase (Strict 5 Seconds)
    // Start Audio and Timer simultaneously
    // Triggers player screen via text
    const roleText =
        "Your role is now shown on your screens. Keep them a secret.";

    // Update UI/Firebase
    setState(() => _narrationText = roleText);
    await _syncNarration(roleText);

    // Play Audio (Non-blocking or managed)
    _playAudioOneShot(
      "assets/voices/GOD_DIALOGUES/card-revealing/roles-revealing.wav",
    );

    // Wait exactly 8 seconds (Audio is ~4s, + extra time for reading)
    await Future.delayed(const Duration(seconds: 8));

    // 3. Clear Roles (Back to Default)
    if (!mounted) return;
    const clearText = " "; // Empty text to reset player screens
    await _syncNarration(clearText);
    setState(() => _narrationText = clearText);

    // Tiny buffer before Night Falls purely for pacing
    await Future.delayed(const Duration(milliseconds: 500));

    // 4. Night Falls Phase
    await _playNarrationStep(
      text:
          "Night falls over the city. Everyone, lower your heads and close your eyes.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/night-falls.wav",
    );

    // 5. Mafia Wake Phase
    // Wait for 4 seconds after Night Falls
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 4));

    await _playNarrationStep(
      text:
          "Mafia, wake up. Choose one person you want to eliminate. Cast your vote silently.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/mafia-wake.wav",
    );

    // 6. Wait for Mafia Vote
    await _waitForAction('mafia_kill');

    // Wait 1 second after vote
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 1));

    // 7. Mafia Sleep Phase
    await _playNarrationStep(
      text: "Mafia, lower your heads and go back to sleep.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/mafia-sleep.wav",
    );

    // 8. Wait 8 seconds
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 8));

    // 9. Healer Wake Phase
    await _playNarrationStep(
      text:
          "Healer, wake up. Choose one person you want to save tonight. Cast your vote.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/healer-wake.wav",
    );

    // 10. Wait for Healer Action
    await _waitForAction('doctor_save');

    // Wait 2 seconds after vote (as requested)
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 2));

    // 11. Healer Sleep Phase
    await _playNarrationStep(
      text: "Healer, lower your head and go back to sleep.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/healer-sleep.wav",
    );

    // 12. Detective Phase (Conditional)
    if (widget.hasDetective) {
      if (!mounted) return;
      await Future.delayed(const Duration(seconds: 4));

      // Wake
      await _playNarrationStep(
        text:
            "Detective, wake up. Choose one person you suspect is mafia. Cast your vote to investigate.",
        audioPath:
            "assets/voices/GOD_DIALOGUES/game-commands/detective-wake.wav",
      );

      // Wait for check
      await _waitForAction('detective_check');

      // Allow time for feedback (Red/Green)
      if (!mounted) return;
      await Future.delayed(const Duration(seconds: 4));

      // Sleep
      await _playNarrationStep(
        text: "Detective, lower your head and go back to sleep.",
        audioPath:
            "assets/voices/GOD_DIALOGUES/game-commands/detective-sleep.wav",
      );
    }

    // 13. Morning Wake Phase (Final)
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 4));

    await _playNarrationStep(
      text: "The night is over. Everyone, wake up and open your eyes.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/morning-wake.wav",
    );
  }

  Future<void> _waitForAction(String actionKey) async {
    final completer = Completer<void>();
    // Listen for the action node creation
    final ref = FirebaseDatabase.instance.ref(
      'sessions/${widget.roomCode}/night_actions/$actionKey',
    );

    // Check if already exists first
    final snapshot = await ref.get();
    if (snapshot.exists) return;

    // Wait for it
    StreamSubscription? sub;
    sub = ref.onValue.listen((event) {
      if (event.snapshot.exists) {
        sub?.cancel();
        if (!completer.isCompleted) completer.complete();
      }
    });

    // Optional: Add a timeout to auto-proceed if they take too long (e.g. 60s)
    // For now, infinite wait as God can manually kill app if stuck, or we can add UI skip later.
    return completer.future;
  }

  Future<void> _syncNarration(String text) async {
    try {
      await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/narration')
          .set(text);
    } catch (e) {
      debugPrint('Error syncing narration: $e');
    }
  }

  Future<void> _playAudioOneShot(String path) async {
    try {
      final sourcePath = path.replaceFirst('assets/', '');
      await _audioPlayer.setSource(AssetSource(sourcePath));
      if (!mounted) return;

      setState(() => _isAudioPlaying = true);
      await _audioPlayer.resume();

      // Auto-reset visuals when done, though manual flow controls it too
      _audioPlayer.onPlayerComplete.first.then((_) {
        if (mounted) setState(() => _isAudioPlaying = false);
      });
    } catch (e) {
      debugPrint("Error playing audio: $e");
    }
  }

  Future<void> _playNarrationStep({
    required String text,
    required String audioPath,
    Duration initialDelay = Duration.zero,
  }) async {
    if (!mounted) return;

    // 1. Update Text & Sync to Firebase
    setState(() {
      _narrationText = text;
    });

    try {
      await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/narration')
          .set(text);
    } catch (e) {
      debugPrint('Error syncing narration: $e');
    }

    // 2. Play Audio if exists
    if (audioPath.isNotEmpty) {
      try {
        final sourcePath = audioPath.replaceFirst('assets/', '');
        await _audioPlayer.setSource(AssetSource(sourcePath));

        if (initialDelay > Duration.zero) {
          await Future.delayed(initialDelay);
        }

        if (!mounted) return;

        setState(() => _isAudioPlaying = true);
        await _audioPlayer.resume();

        // Wait for completion
        // Wait for completion with safety timeout
        final completer = Completer<void>();
        _audioSubscription?.cancel(); // Cancel any previous
        _audioSubscription = _audioPlayer.onPlayerComplete.listen((event) {
          if (!completer.isCompleted) completer.complete();
        });

        // Add 10s timeout or wait for completion
        // Most clips are < 10s. If longer, increase this.
        await completer.future.timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            debugPrint("Audio timed out: $audioPath");
            // If timed out, we assume it's done enough to proceed
          },
        );

        _audioSubscription?.cancel();

        if (mounted) {
          setState(() => _isAudioPlaying = false);
        }
      } catch (e) {
        debugPrint("Error playing audio ($audioPath): $e");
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.gamepad, color: Colors.grey),
                  const SizedBox(width: 10),
                  const Text(
                    "Game in Progress...",
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(width: 20),
                  TextButton.icon(
                    onPressed: () {
                      // Force proceed by fulfilling current wait conditions manually (hacky but useful)
                      // OR just let God trigger next sounds?
                      // Better: Trigger the 'completer' mechanism via Firebase?
                      // Simple way: Write dummy data to the node we are waiting for.
                      _skipCurrentPhase();
                    },
                    icon: const Icon(Icons.skip_next, color: Colors.white),
                    label: const Text(
                      "SKIP PHASE",
                      style: TextStyle(color: Colors.white),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.red[900],
                    ),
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

  void _skipCurrentPhase() {
    // Determine what we are likely waiting for based on narration text
    // This is a rough heuristic to unblock the game
    String? nodeKey;
    if (_narrationText.toLowerCase().contains("mafia")) {
      nodeKey = "mafia_kill";
    } else if (_narrationText.toLowerCase().contains("healer")) {
      nodeKey = "doctor_save";
    } else if (_narrationText.toLowerCase().contains("detective")) {
      nodeKey = "detective_check";
    }

    if (nodeKey != null) {
      debugPrint("Skipping phase: Writing dummy value to $nodeKey");
      FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/night_actions/$nodeKey')
          .set("SKIPPED_BY_GOD");
      // Note: The listener handles 'exists', so any value works.
      // Ideally downstream logic handles "SKIPPED_BY_GOD" smoothly,
      // but for now it just unblocks the waitForAction.
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Cannot skip this phase (not waiting for input)."),
        ),
      );
    }
  }
}
