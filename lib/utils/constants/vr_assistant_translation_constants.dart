import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';

class VrAssistantTranslationConstants {
  const VrAssistantTranslationConstants._();

  static const String statusReady = 'Listo';
  static const String statusCapturingView = 'Capturando la vista…';
  static const String statusConsultingAssistant = 'Consultando al asistente…';
  static const String statusReplyReady = 'Respuesta lista';
  static const String statusCancelled = 'Cancelado';
  static const String statusCancellingInFlight =
      'Cancelado. Finalizando la consulta…';
  static const String statusExecutingAction = 'Ejecutando acción espacial…';
  static const String statusActionExecuted = 'Acción ejecutada';

  static const String errorNoCaptureAvailable =
      'No hay una captura disponible en esta experiencia.';
  static const String errorCaptureTimeout =
      'La captura tardó demasiado. Espera a que termine antes de reintentar.';
  static const String errorInvalidCapture =
      'No se pudo obtener una captura válida de esta experiencia.';
  static const String errorCaptureFormat = 'La captura debe ser PNG o JPEG.';
  static const String errorRequestTimeout =
      'El asistente tardó demasiado. Espera a que termine antes de reintentar.';
  static const String errorRequestFailed =
      'No se pudo completar la consulta. Inténtalo de nuevo.';
  static const String errorEmptyProviderReply =
      'El proveedor de IA devolvió una respuesta vacía.';
  static const String errorActionNotAllowed =
      'La acción propuesta no está permitida en esta experiencia.';
  static const String errorInvalidToolArguments =
      'Los argumentos de la herramienta espacial no cumplen el esquema requerido.';
  static const String errorToolNotFound =
      'La herramienta espacial solicitada no está registrada.';
  static const String errorNeomageBridgeNotConfigured =
      'El puente de Neomage no está configurado.';

  static const String errorInvalidPromptPrefix =
      'Escribe una pregunta de hasta ';
  static const String errorInvalidPromptSuffix = ' caracteres.';

  static const String argErrorPositiveTimeouts =
      'Assistant timeouts must be positive.';
  static const String argErrorPositiveMaxResponseBytes =
      'Provider maxResponseBytes must be positive.';
  static const String argErrorPositiveCaptureTimeout =
      'Capture timeout must be positive.';
  static const String argErrorImageBytesAndMimeTogether =
      'Image bytes and MIME type must be supplied together.';
  static const String argErrorSupportedImageFormats =
      'Only PNG and JPEG images are supported.';
  static const String argErrorContextLimits =
      'Assistant context exceeds collection limits.';
  static const String argErrorContextMapKeys =
      'Assistant context map keys must be strings.';
  static const String argErrorContextFiniteValues =
      'Assistant context requires finite JSON-like values.';
  static const String argErrorToolNameEmpty = 'Tool name must not be empty.';
  static const String argErrorUnsupportedToolSchema =
      'Tool parameterSchema uses unsupported keywords or malformed constraints.';
  static const String argErrorEndpointEmpty =
      'Provider endpoint URL must not be empty.';
  static const String argErrorModelIdEmpty =
      'Provider model ID must not be empty.';
  static const String argErrorNeomageHandlerRequired =
      'Either a VrNeomageAgentBridge or an onQuery callback must be supplied.';

  static String promptLengthError(int maxCharacters) =>
      '$errorInvalidPromptPrefix$maxCharacters$errorInvalidPromptSuffix';

  static const Map<String, String> esTranslations = <String, String>{
    statusReady: statusReady,
    statusCapturingView: statusCapturingView,
    statusConsultingAssistant: statusConsultingAssistant,
    statusReplyReady: statusReplyReady,
    statusCancelled: statusCancelled,
    statusCancellingInFlight: statusCancellingInFlight,
    statusExecutingAction: statusExecutingAction,
    statusActionExecuted: statusActionExecuted,
    errorNoCaptureAvailable: errorNoCaptureAvailable,
    errorCaptureTimeout: errorCaptureTimeout,
    errorInvalidCapture: errorInvalidCapture,
    errorCaptureFormat: errorCaptureFormat,
    errorRequestTimeout: errorRequestTimeout,
    errorRequestFailed: errorRequestFailed,
    errorEmptyProviderReply: errorEmptyProviderReply,
    errorActionNotAllowed: errorActionNotAllowed,
    errorInvalidToolArguments: errorInvalidToolArguments,
    errorToolNotFound: errorToolNotFound,
    errorNeomageBridgeNotConfigured: errorNeomageBridgeNotConfigured,
  };

  static const Map<String, String> enTranslations = <String, String>{
    statusReady: 'Ready',
    statusCapturingView: 'Capturing view…',
    statusConsultingAssistant: 'Consulting assistant…',
    statusReplyReady: 'Reply ready',
    statusCancelled: 'Cancelled',
    statusCancellingInFlight: 'Cancelled. Finishing request…',
    statusExecutingAction: 'Executing spatial action…',
    statusActionExecuted: 'Action executed',
    errorNoCaptureAvailable: 'No view capture available in this experience.',
    errorCaptureTimeout:
        'Capture timed out. Wait for it to finish before retrying.',
    errorInvalidCapture: 'Could not capture a valid frame from this experience.',
    errorCaptureFormat: 'Capture must be PNG or JPEG.',
    errorRequestTimeout:
        'The assistant timed out. Wait for it to finish before retrying.',
    errorRequestFailed: 'Could not complete the request. Please try again.',
    errorEmptyProviderReply: 'The AI provider returned an empty response.',
    errorActionNotAllowed:
        'The proposed action is not allowed in this experience.',
    errorInvalidToolArguments:
        'Spatial tool arguments do not match the required schema.',
    errorToolNotFound: 'The requested spatial tool is not registered.',
    errorNeomageBridgeNotConfigured: 'The Neomage bridge is not configured.',
  };

  static void registerTranslations() {
    VrTranslationRegistry.registerModule(
      moduleId: 'vrlizate_assistant',
      es: esTranslations,
      en: enTranslations,
    );
  }

  static String localized(String key) {
    registerTranslations();
    return key.tr;
  }
}
