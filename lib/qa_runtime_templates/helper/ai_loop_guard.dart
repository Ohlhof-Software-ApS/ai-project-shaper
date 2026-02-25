class AiLoopGuardConfig {
  final Duration maxDuration;
  final int maxSteps;
  final int repeatedStateThreshold;

  const AiLoopGuardConfig({
    this.maxDuration = const Duration(hours: 1),
    this.maxSteps = 120,
    this.repeatedStateThreshold = 6,
  });
}

class AiLoopGuardState {
  final DateTime startedAt;
  final int stepCount;
  final String? lastStateHash;
  final int repeatedStateCount;
  final String? terminationReason;

  const AiLoopGuardState({
    required this.startedAt,
    required this.stepCount,
    required this.lastStateHash,
    required this.repeatedStateCount,
    required this.terminationReason,
  });

  AiLoopGuardState copyWith({
    DateTime? startedAt,
    int? stepCount,
    String? lastStateHash,
    int? repeatedStateCount,
    String? terminationReason,
    bool clearTerminationReason = false,
  }) {
    return AiLoopGuardState(
      startedAt: startedAt ?? this.startedAt,
      stepCount: stepCount ?? this.stepCount,
      lastStateHash: lastStateHash ?? this.lastStateHash,
      repeatedStateCount: repeatedStateCount ?? this.repeatedStateCount,
      terminationReason:
          clearTerminationReason ? null : (terminationReason ?? this.terminationReason),
    );
  }

  Map<String, dynamic> toJson() => {
        'startedAt': startedAt.toIso8601String(),
        'stepCount': stepCount,
        'lastStateHash': lastStateHash,
        'repeatedStateCount': repeatedStateCount,
        'terminationReason': terminationReason,
      };
}

class AiLoopGuardDecision {
  final bool canContinue;
  final String? reason;

  const AiLoopGuardDecision({required this.canContinue, this.reason});
}

class AiLoopGuard {
  final AiLoopGuardConfig config;
  AiLoopGuardState _state;

  AiLoopGuard({AiLoopGuardConfig? config, DateTime? startedAt})
      : config = config ?? const AiLoopGuardConfig(),
        _state = AiLoopGuardState(
          startedAt: startedAt ?? DateTime.now(),
          stepCount: 0,
          lastStateHash: null,
          repeatedStateCount: 0,
          terminationReason: null,
        );

  AiLoopGuardState get state => _state;

  AiLoopGuardDecision next({required String stateHash}) {
    final now = DateTime.now();

    if (now.difference(_state.startedAt) > config.maxDuration) {
      _state = _state.copyWith(terminationReason: 'maxDuration reached');
      return const AiLoopGuardDecision(canContinue: false, reason: 'maxDuration reached');
    }

    if (_state.stepCount >= config.maxSteps) {
      _state = _state.copyWith(terminationReason: 'maxSteps reached');
      return const AiLoopGuardDecision(canContinue: false, reason: 'maxSteps reached');
    }

    var repeated = 0;
    if (_state.lastStateHash == stateHash && stateHash.trim().isNotEmpty) {
      repeated = _state.repeatedStateCount + 1;
    }

    if (repeated >= config.repeatedStateThreshold) {
      _state = _state.copyWith(
        repeatedStateCount: repeated,
        terminationReason: 'repeatedState threshold reached',
      );
      return const AiLoopGuardDecision(
        canContinue: false,
        reason: 'repeatedState threshold reached',
      );
    }

    _state = _state.copyWith(
      stepCount: _state.stepCount + 1,
      lastStateHash: stateHash,
      repeatedStateCount: repeated,
      clearTerminationReason: true,
    );

    return const AiLoopGuardDecision(canContinue: true);
  }
}
