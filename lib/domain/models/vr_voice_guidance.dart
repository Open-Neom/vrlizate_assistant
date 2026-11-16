/// Hands-free spatial voice motion, UI commands, and intent routing contracts
/// shared across VRlizate SDK (`vrlizate_assistant` and `vrlizate_tracking`)
/// and host assistant implementations (such as Open Neom `neom_vr`).
library;

/// Continuous 3D movement command spoken to the VR assistant (replaces thumbstick/turn).
enum VrVoiceMotionKind {
  walkForward,
  walkBackward,
  strafeLeft,
  strafeRight,
  turnLeft,
  turnRight,
  turnAround,
  stop,
}

/// Hands-free UI & navigation action spoken to the VR assistant (replaces A/B/L).
enum VrVoiceUiCommand {
  openMenu,
  closeMenu,
  nextItem,
  previousItem,
  confirmSelect,
  goBack,
}

/// Canonical spatial action resolved from a spoken or typed assistant utterance.
enum VrVoiceActionType {
  jumpToWing,
  launchExperience,
  moveInSpace,
  goToPoint,
  uiCommand,
  changeLook,
  changeResolution,
  recenter,
  switchCatalog2D,
  conversationalGuidance,
}

/// SDK-neutral voice guidance contract returned by any [VrVoiceIntentRouter].
abstract interface class VrVoiceGuidance {
  VrVoiceActionType get actionType;
  String get speechResponse;
  String get summaryEs;
  String? get targetWingId;
  String? get targetDemoId;
  String? get targetDemoTitle;
  VrVoiceMotionKind? get motionKind;
  double get motionDurationSeconds;
  VrVoiceUiCommand? get uiCommand;
  double get confidence;
}

/// Concrete immutable [VrVoiceGuidance] implementation for standalone SDK use.
class VrBasicVoiceGuidance implements VrVoiceGuidance {
  const VrBasicVoiceGuidance({
    required this.actionType,
    required this.speechResponse,
    this.targetWingId,
    this.targetDemoId,
    this.targetDemoTitle,
    this.motionKind,
    this.motionDurationSeconds = 2.2,
    this.uiCommand,
    this.confidence = 0.95,
  });

  @override
  final VrVoiceActionType actionType;
  @override
  final String speechResponse;
  @override
  final String? targetWingId;
  @override
  final String? targetDemoId;
  @override
  final String? targetDemoTitle;
  @override
  final VrVoiceMotionKind? motionKind;
  @override
  final double motionDurationSeconds;
  @override
  final VrVoiceUiCommand? uiCommand;
  @override
  final double confidence;

  @override
  String get summaryEs => switch (actionType) {
    VrVoiceActionType.launchExperience =>
      'Abrir experiencia: ${targetDemoTitle ?? targetDemoId ?? ""}',
    VrVoiceActionType.jumpToWing =>
      'Ir a zona: ${targetWingId ?? "Plaza Central"}',
    VrVoiceActionType.moveInSpace =>
      'Movimiento 3D: ${motionKind?.name ?? ""} (${motionDurationSeconds.toStringAsFixed(1)}s)',
    VrVoiceActionType.goToPoint => 'Ir a punto frente a la mirada',
    VrVoiceActionType.uiCommand => 'Acción UI: ${uiCommand?.name ?? ""}',
    VrVoiceActionType.recenter => 'Recentrar horizonte',
    VrVoiceActionType.changeLook => 'Cambiar estilo visual',
    VrVoiceActionType.changeResolution => 'Cambiar calidad',
    VrVoiceActionType.switchCatalog2D => 'Catálogo 2D',
    VrVoiceActionType.conversationalGuidance => 'Guía conversacional',
  };
}

/// Pluggable natural-language voice intent router for VRlizate SDK.
///
/// Host integrations (such as `neom_vr`'s `ItzliVrAssistant`) can either be
/// passed directly to `VrDesktopBeaconStation(voiceRouter: ...)` or registered
/// globally via [VrVoiceIntentRouter.defaultFactory].
abstract interface class VrVoiceIntentRouter {
  VrVoiceGuidance interpretRequest(String userSpeech);

  /// Optional host-registered factory (e.g. `ItzliVrAssistant.new` registered
  /// by `neom_vr`). Falls back to [VrDefaultSpanishVoiceRouter] when unset.
  static VrVoiceIntentRouter Function()? defaultFactory;

  static VrVoiceIntentRouter createDefault() =>
      defaultFactory?.call() ?? const VrDefaultSpanishVoiceRouter();
}

/// Built-in deterministic Spanish hands-free voice router for standalone
/// VRlizate SDK hosts when no custom [VrVoiceIntentRouter] is registered.
class VrDefaultSpanishVoiceRouter implements VrVoiceIntentRouter {
  const VrDefaultSpanishVoiceRouter();

  static final RegExp _wakePrefix = RegExp(
    r'^(?:hey\s+(?:vr|ve\s*erre|viar)|vr)[\s,.:;!-]*',
    caseSensitive: false,
  );

  @override
  VrVoiceGuidance interpretRequest(String userSpeech) {
    final raw = userSpeech.trim();
    final hasWake = _wakePrefix.hasMatch(raw);
    final cleaned = raw.replaceFirst(_wakePrefix, '').trim();
    final lower = cleaned.toLowerCase();

    if (lower.isEmpty) {
      if (hasWake) {
        return const VrBasicVoiceGuidance(
          actionType: VrVoiceActionType.uiCommand,
          uiCommand: VrVoiceUiCommand.openMenu,
          speechResponse:
              'Aquí estoy. Di una experiencia, «camina adelante» o elige en el menú.',
        );
      }
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.conversationalGuidance,
        speechResponse:
            'Te escucho. Di «camina adelante», «gira a la derecha», «menú» o «volver al inicio».',
      );
    }

    // Built-in Plaza / Experience quick matches for SDK demos
    if (lower.contains('plaza artz') || lower.contains('artz')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.launchExperience,
        targetDemoId: 'mall_plaza_artz_mx',
        targetDemoTitle: 'Plaza Artz Pedregal 360°',
        speechResponse: 'Abriendo Plaza Artz Pedregal 360°.',
      );
    }
    if (lower.contains('ciudad solar') || lower.contains('solar city')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.launchExperience,
        targetDemoId: 'ecosystems_solar_city',
        targetDemoTitle: 'Ciudad Solar',
        speechResponse: 'Viajando a Ciudad Solar.',
      );
    }
    if (lower.contains('tv gratis') || lower.contains('pluto')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.launchExperience,
        targetDemoId: 'vr_free_tv',
        targetDemoTitle: 'TV & Cine Gratis 24/7',
        speechResponse: 'Abriendo TV y Cine Gratis.',
      );
    }

    final duration = (lower.contains('bastante') || lower.contains('mucho'))
        ? 4.0
        : (lower.contains('poco') || lower.contains('paso') ? 1.2 : 2.2);

    if (lower.contains('detente') ||
        lower.contains('alto') ||
        lower.contains('frena') ||
        lower == 'para') {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.stop,
        motionDurationSeconds: 0.0,
        speechResponse: 'Movimiento detenido.',
      );
    }
    if (lower.contains('media vuelta') || lower.contains('date la vuelta')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.turnAround,
        speechResponse: 'Dando media vuelta.',
      );
    }
    if ((lower.contains('gira') || lower.contains('volta')) &&
        lower.contains('derecha')) {
      return VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.turnRight,
        motionDurationSeconds: duration,
        speechResponse: 'Girando a la derecha.',
      );
    }
    if ((lower.contains('gira') || lower.contains('volta')) &&
        lower.contains('izquierda')) {
      return VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.turnLeft,
        motionDurationSeconds: duration,
        speechResponse: 'Girando a la izquierda.',
      );
    }
    if (lower.contains('camina') ||
        lower.contains('avanza') ||
        lower.contains('adelante')) {
      return VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.walkForward,
        motionDurationSeconds: duration,
        speechResponse: 'Avanzando hacia adelante.',
      );
    }
    if (lower.contains('retrocede') ||
        lower.contains('atrás') ||
        lower.contains('atras')) {
      return VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.moveInSpace,
        motionKind: VrVoiceMotionKind.walkBackward,
        motionDurationSeconds: duration,
        speechResponse: 'Retrocediendo.',
      );
    }
    if (lower.contains('recentra') || lower.contains('centrar vista')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.recenter,
        speechResponse: 'Vista recentrada.',
      );
    }
    if (lower.contains('cierra') &&
        (lower.contains('menú') || lower.contains('menu'))) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.closeMenu,
        speechResponse: 'Cerrando menú.',
      );
    }
    if (lower.contains('menú') || lower.contains('menu')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.openMenu,
        speechResponse: 'Abriendo menú espacial.',
      );
    }
    if (lower.contains('siguiente')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.nextItem,
        speechResponse: 'Siguiente opción.',
      );
    }
    if (lower.contains('anterior')) {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.previousItem,
        speechResponse: 'Opción anterior.',
      );
    }
    if (lower.contains('seleccionar') ||
        lower.contains('confirmar') ||
        lower == 'entrar') {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.confirmSelect,
        speechResponse: 'Seleccionando opción activa.',
      );
    }
    if (lower.contains('volver al inicio') ||
        lower.contains('ir al inicio') ||
        lower.contains('salir') ||
        lower == 'atrás' ||
        lower == 'inicio') {
      return const VrBasicVoiceGuidance(
        actionType: VrVoiceActionType.uiCommand,
        uiCommand: VrVoiceUiCommand.goBack,
        speechResponse: 'Regresando al inicio.',
      );
    }
    return VrBasicVoiceGuidance(
      actionType: VrVoiceActionType.conversationalGuidance,
      speechResponse: 'Orden recibida: «$cleaned».',
    );
  }
}
