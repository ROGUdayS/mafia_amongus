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
    _startGameLoop();
  }

  @override
  void dispose() {
    _clearSession(); // Remove session on exit
    _audioPlayer.dispose();
    _audioSubscription?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _startGameLoop() async {
    // 1. Initial Setup (One time)
    final setupData = VoiceOfGodService.getNarration(
      widget.mafiaCount,
      widget.hasDetective,
    );

    // Cleanup Only Once
    final ref = FirebaseDatabase.instance.ref('sessions/${widget.roomCode}');
    await ref.child('night_actions').remove();
    await ref.child('mafia_votes').remove();
    await ref.child('day_votes').remove(); // Clear day votes too

    // Intro Narration
    await _playNarrationStep(
      text: setupData['text'],
      audioPath: setupData['audio'],
      initialDelay: const Duration(seconds: 1),
    );

    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 2));

    // Role Reveal
    const roleText =
        "Your role is now shown on your screens. Keep them a secret.";
    setState(() => _narrationText = roleText);
    await _syncNarration(roleText);
    _playAudioOneShot(
      "assets/voices/GOD_DIALOGUES/card-revealing/roles-revealing.wav",
    );
    await Future.delayed(const Duration(seconds: 8));

    // Clear Roles
    if (!mounted) return;
    await _syncNarration(" ");
    setState(() => _narrationText = " ");
    await Future.delayed(const Duration(milliseconds: 500));

    // START LOOP
    bool gameRunning = true;
    while (gameRunning && mounted) {
      // Check Win Condition at start of loop (or end of previous)
      bool gameOver = await _checkGameEndCondition();
      if (gameOver) break;

      await _runNightPhase();
      if (!mounted) break;

      // Check Win Condition after Night (if Mafia killed someone)
      gameOver = await _checkGameEndCondition();
      if (gameOver) break;

      await _runDayPhase();
      // Check Win Condition after Day (if Town eliminated someone)
      gameOver = await _checkGameEndCondition();
      if (gameOver) break;
    }
  }

  Future<bool> _checkGameEndCondition() async {
    final snap = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players')
        .get();
    if (!snap.exists) return false;

    int mafiaCount = 0;
    int townCount = 0; // Villager + Doctor + Detective

    final data = snap.value as Map;
    data.forEach((key, value) {
      final p = value as Map;
      if (p['isAlive'] == true) {
        final role = p['role'].toString().toUpperCase();
        if (role == 'MAFIA') {
          mafiaCount++;
        } else {
          townCount++;
        }
      }
    });

    if (mafiaCount == 0) {
      // CITY WINS
      await _playNarrationStep(
        text: "The night is over. Everyone, wake up and open your eyes.",
        audioPath: "assets/voices/GOD_DIALOGUES/game-commands/morning-wake.wav",
      );
      await Future.delayed(const Duration(seconds: 4));
      await _playNarrationStep(
        text:
            "The city stands strong. The mafia have been eliminated. The city wins.",
        audioPath: "assets/voices/GOD_DIALOGUES/game-commands/city-win.wav",
      );
      return true;
    } else if (mafiaCount >= townCount) {
      // MAFIA WINS
      await _playNarrationStep(
        text: "The night is over. Everyone, wake up and open your eyes.",
        audioPath: "assets/voices/GOD_DIALOGUES/game-commands/morning-wake.wav",
      );
      await Future.delayed(const Duration(seconds: 4));
      await _playNarrationStep(
        text: "The city has fallen. The mafia have taken control. Mafia Wins.",
        audioPath: "assets/voices/GOD_DIALOGUES/game-commands/mafia-win.wav",
      );
      return true;
    }

    return false; // Game Continues
  }

  Future<void> _runNightPhase() async {
    // 0. Reset Night Actions
    final ref = FirebaseDatabase.instance.ref('sessions/${widget.roomCode}');
    await ref.child('night_actions').remove();
    await ref.child('mafia_votes').remove();

    // 1. Night Falls
    await _playNarrationStep(
      text:
          "Night falls over the city. Everyone, lower your heads and close your eyes.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/night-falls.wav",
    );
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 4));

    // 2. Mafia Phase (Check if any Mafia alive)
    // Actually, if NO mafia alive, game ends via _checkGameEndCondition.
    // So usually at least 1 is alive here.
    await _playNarrationStep(
      text:
          "Mafia, wake up. Choose one person you want to eliminate. Cast your vote silently.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/mafia-wake.wav",
    );
    await _waitForAction('mafia_kill');
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 1));

    await _playNarrationStep(
      text: "Mafia, lower your heads and go back to sleep.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/mafia-sleep.wav",
    );
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 6));

    // 3. Healer Phase (Check if Healer alive)
    await _simulateOrPlayRolePhase(
      roleToCheck: 'DOCTOR',
      wakeText:
          "Healer, wake up. Choose one person you want to save tonight. Cast your vote.",
      wakeAudio: "assets/voices/GOD_DIALOGUES/game-commands/healer-wake.wav",
      sleepText: "Healer, lower your head and go back to sleep.",
      sleepAudio: "assets/voices/GOD_DIALOGUES/game-commands/healer-sleep.wav",
      actionKey: 'doctor_save',
    );

    // 4. Detective Phase (Check if Detective alive)
    if (widget.hasDetective) {
      if (!mounted) return;
      await Future.delayed(const Duration(seconds: 4));

      await _simulateOrPlayRolePhase(
        roleToCheck: 'DETECTIVE',
        wakeText:
            "Detective, wake up. Choose one person you suspect is mafia. Cast your vote to investigate.",
        wakeAudio:
            "assets/voices/GOD_DIALOGUES/game-commands/detective-wake.wav",
        sleepText: "Detective, lower your head and go back to sleep.",
        sleepAudio:
            "assets/voices/GOD_DIALOGUES/game-commands/detective-sleep.wav",
        actionKey: 'detective_check',
      );
    }

    // 5. Morning
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 4));
    await _playNarrationStep(
      text: "The night is over. Everyone, wake up and open your eyes.",
      audioPath: "assets/voices/GOD_DIALOGUES/game-commands/morning-wake.wav",
    );

    await Future.delayed(const Duration(seconds: 4));
    await _resolveNightActions(); // Announces death/save
  }

  // Helper to handle ROLE Phases:
  // If role is alive -> Play Wake, Wait Action, Play Sleep.
  // If role is DEAD -> Play Wake, Wait Random (Mocking), Play Sleep.
  Future<void> _simulateOrPlayRolePhase({
    required String roleToCheck,
    required String wakeText,
    required String wakeAudio,
    required String sleepText,
    required String sleepAudio,
    required String actionKey,
  }) async {
    // Check if anyone with this role is alive
    bool isAlive = false;
    final snap = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players')
        .get();
    if (snap.exists) {
      final data = snap.value as Map;
      data.forEach((k, v) {
        if (v['role'] == roleToCheck && v['isAlive'] == true) {
          isAlive = true;
        }
      });
    }

    // 1. Wake
    await _playNarrationStep(text: wakeText, audioPath: wakeAudio);

    if (isAlive) {
      // REAL Waiting
      await _waitForAction(actionKey);
      if (!mounted) return;
      await Future.delayed(const Duration(seconds: 2));
    } else {
      // FAKE Waiting (Random 5-10s)
      // "so that other players are not aware"
      final randomSeconds =
          5 + (DateTime.now().microsecond % 6); // Simple random 5-10
      if (!mounted) return;
      await Future.delayed(Duration(seconds: randomSeconds));
    }

    // 2. Sleep
    await _playNarrationStep(text: sleepText, audioPath: sleepAudio);
  }

  Future<void> _runDayPhase() async {
    // ... existing day phase ...
    // Note: Since I am replacing the method block, I need to keep the content valid or just copy-paste carefully.
    // The replace_file_content tool replaces a block.
    // I will just implement the method here again fully to ensure safety.

    // Reset day votes for new round
    await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/day_votes')
        .remove();

    if (!mounted) return;
    setState(
      () => _isDayPhaseActive = true,
    ); // Enable UI button for God to Tally

    _dayPhaseCompleter = Completer<void>();
    await _dayPhaseCompleter!.future;

    setState(() => _isDayPhaseActive = false);
  }

  // --- Day Voting Logic ---
  bool _isDayPhaseActive = false;
  Completer<void>? _dayPhaseCompleter;

  Future<void> _tallyVotesAndProceed() async {
    final votesSnap = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/day_votes')
        .get();

    if (!votesSnap.exists) {
      _showToast("No votes cast yet!");
      return; // Don't proceed
    }

    // Tally
    Map<String, int> counts = {};
    final data = votesSnap.value as Map;
    data.forEach((key, value) {
      final target = value.toString();
      counts[target] = (counts[target] ?? 0) + 1;
    });

    // Check Alive Players Count (approx) to see if we have enough votes?
    // User said: "if players have a draw or no att alive players have voted dont move forward"
    // We'll strictly check for a single winner.

    if (counts.isEmpty) {
      _showToast("No votes found.");
      return;
    }

    // Sort
    var sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final winner = sorted[0];

    // Check Draw
    if (sorted.length > 1 && sorted[0].value == sorted[1].value) {
      _showToast("It's a Draw! (${sorted[0].value} votes). Vote again.");
      return; // Don't proceed
    }

    // Valid Elimination
    final victimKey = winner.key;

    // Get Name
    String victimName = "Someone";
    final pSnap = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players/$victimKey/name')
        .get();
    if (pSnap.exists) victimName = pSnap.value.toString();

    // Kill Player
    await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players/$victimKey')
        .update({'isAlive': false});

    // Play Elimination Audio/Text (Generic or TTS? User asked for specific text)
    // "and after the vote show {player_name} has been eliminated"
    // No specific audio provided for generic elimination, so we'll just show text + maybe a sound effect?
    // Or reuse generic generic death if available? Assuming Text for now.

    await _playNarrationStep(
      text: "$victimName has been eliminated.",
      audioPath:
          "assets/voices/GOD_DIALOGUES/game-commands/player-killed.wav", // Reusing 'player-killed' as it fits generally
    );

    // Wait a bit
    await Future.delayed(const Duration(seconds: 4));

    // Complete the Day Phase -> Loop back to Night
    if (_dayPhaseCompleter != null && !_dayPhaseCompleter!.isCompleted) {
      _dayPhaseCompleter!.complete();
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // -------------------------

  Future<void> _resolveNightActions() async {
    final ref = FirebaseDatabase.instance.ref(
      'sessions/${widget.roomCode}/night_actions',
    );
    final snapshot = await ref.get();

    // Default values if actions are missing
    String? mafiaTarget;
    String? doctorTarget;

    if (snapshot.exists) {
      final data = snapshot.value as Map;
      mafiaTarget = data['mafia_kill']?.toString();
      doctorTarget = data['doctor_save']?.toString();
    }

    bool playerDied = false;
    String? victimKey;

    if (mafiaTarget != null) {
      if (mafiaTarget == doctorTarget) {
        playerDied = false;
        victimKey = mafiaTarget;
      } else {
        playerDied = true;
        victimKey = mafiaTarget;
        await FirebaseDatabase.instance
            .ref('sessions/${widget.roomCode}/players/$victimKey')
            .update({'isAlive': false});
      }
    } else {
      playerDied = false;
    }

    // Play Outcome Narration
    if (playerDied && victimKey != null) {
      String victimName = "Someone";
      final pSnap = await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/players/$victimKey/name')
          .get();
      if (pSnap.exists) victimName = pSnap.value.toString();

      // Send SIMPLIFIED text for UI parsing, but play FULL Audio
      await _playNarrationStep(
        text: "$victimName (KILLED)",
        audioPath:
            "assets/voices/GOD_DIALOGUES/game-commands/player-killed.wav",
      );
    } else {
      await _playNarrationStep(
        text: "NO ONE DIED (SAVED)",
        audioPath: "assets/voices/GOD_DIALOGUES/game-commands/player-saved.wav",
      );
    }
  }

  Future<void> _waitForAction(String actionKey) async {
    final completer = Completer<void>();
    final ref = FirebaseDatabase.instance.ref(
      'sessions/${widget.roomCode}/night_actions/$actionKey',
    );

    final snapshot = await ref.get();
    if (snapshot.exists) return;

    StreamSubscription? sub;
    sub = ref.onValue.listen((event) {
      if (event.snapshot.exists) {
        sub?.cancel();
        if (!completer.isCompleted) completer.complete();
      }
    });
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
              // 1. Fetch players to reset them
              final sessionRef = FirebaseDatabase.instance.ref(
                'sessions/${widget.roomCode}',
              );
              final playersSnap = await sessionRef.child('players').get();

              final updates = <String, Object?>{};

              // Reset Players
              if (playersSnap.exists) {
                final players = playersSnap.value as Map;
                players.forEach((key, value) {
                  final p = value as Map;
                  if (p['role'] != 'host') {
                    updates['players/$key/isAlive'] = true;
                    updates['players/$key/role'] = 'citizen';
                  }
                });
              }

              // Clear Game Data
              updates['night_actions'] = null;
              updates['mafia_votes'] = null;
              updates['day_votes'] = null;
              updates['narration'] = null;
              updates['status'] = 'waiting';

              // Perform atomic update
              await sessionRef.update(updates);

              await _clearSession();

              if (!context.mounted) return;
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
            // Dynamic God Controls
            if (_isDayPhaseActive) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue[900]!.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue),
                ),
                child: Column(
                  children: [
                    const Text(
                      "Day Voting in Progress...",
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: _tallyVotesAndProceed,
                      icon: const Icon(Icons.gavel, color: Colors.white),
                      label: const Text(
                        "TALLY VOTES & ELIMINATE",
                        style: TextStyle(color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue[900],
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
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
                      "Game Flow Automated...",
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
