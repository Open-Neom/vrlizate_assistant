import 'package:flutter/foundation.dart';
import 'package:vrlizate_assistant/vrlizate_assistant.dart';

/// Escenario 1: Registrar herramientas espaciales con JSON Schema estricto
/// (`VrAssistantToolRegistry`) y construir un contexto acotado por `allowedActions`.
void scenarioToolRegistryAndScopedContext() {
  final tools = VrAssistantToolRegistry(
    initialTools: [
      VrAssistantToolDefinition(
        name: 'openRoom',
        description: 'Abre una sala espacial por su identificador.',
        parameterSchema: const {
          'type': 'object',
          'properties': {
            'room': {
              'type': 'string',
              'enum': ['cinema', 'arcade', 'observatory'],
            },
          },
          'required': ['room'],
          'additionalProperties': false,
        },
        handler: (args) async => 'Sala abierta: ${args['room']}',
      ),
    ],
  );

  final context = VrAssistantContext(
    experienceId: 'nexus_home',
    title: 'Plaza VRlizate',
    details: const {'room': 'lobby', 'mode': '2D'},
    allowedActions: const {'openRoom'},
  );
  final enriched = tools.enrichContext(context);
  final request = VrAssistantRequest(
    text: 'Llévame a la sala de cine.',
    context: enriched,
  );

  assert(!request.hasImage && request.context.allowedActions.contains('openRoom'));
  debugPrint(
    '[1] Contexto seguro preparado para "${request.context.title}" con '
    'herramientas permitidas: ${request.context.allowedActions}',
  );
}

/// Escenario 2: Configurar proveedores LLM agnósticos (Gemini, OpenAI, Claude u Ollama local).
void scenarioUniversalAiProviderConfigs() {
  final gemini = VrAiProviderConfig.gemini(apiKey: 'demo-key-placeholder');
  final ollamaLocal = VrAiProviderConfig.ollama(modelId: 'llama3.2');

  assert(gemini.providerType == VrAiProviderType.gemini);
  assert(ollamaLocal.providerType == VrAiProviderType.ollama);
  debugPrint(
    '[2] Proveedores configurados: ${gemini.providerType.name} (${gemini.modelId}) y '
    '${ollamaLocal.providerType.name} (${ollamaLocal.modelId})',
  );
}

/// Escenario 3: Orquestar una consulta con un proveedor personalizado (`VrNeomageAssistantProvider`)
/// y ejecutar de forma segura la acción propuesta dentro del alcance permitido.
Future<void> scenarioControllerAskAndExecuteAction() async {
  var openedRoom = '';
  final tools = VrAssistantToolRegistry(
    initialTools: [
      VrAssistantToolDefinition(
        name: 'openRoom',
        description: 'Abre una sala espacial.',
        parameterSchema: const {
          'type': 'object',
          'properties': {
            'room': {'type': 'string'},
          },
          'required': ['room'],
        },
        handler: (args) async {
          openedRoom = args['room'] as String;
          return 'Abierta $openedRoom';
        },
      ),
    ],
  );

  final provider = VrNeomageAssistantProvider(
    toolRegistry: tools,
    onQuery: (_) async => {
      'role': 'assistant',
      'content': [
        {'type': 'text', 'text': 'Abriendo la sala de cine.'},
        {
          'type': 'tool_use',
          'id': 'call_1',
          'name': 'openRoom',
          'input': {'room': 'cinema'},
        },
      ],
    },
  );

  final controller = VrAssistantController(
    provider: provider,
    toolRegistry: tools,
  );

  final reply = await controller.ask(
    'Abre el cine',
    context: VrAssistantContext(
      experienceId: 'home',
      title: 'Lobby',
      allowedActions: const {'openRoom'},
    ),
  );
  assert(reply != null && reply.hasAction);
  await controller.executeLastAction(allowedActions: const {'openRoom'});
  assert(openedRoom == 'cinema');
  debugPrint('[3] Asistente respondió "${reply!.text}" y ejecutó openRoom($openedRoom)');
  controller.dispose();
}

Future<void> main() async {
  scenarioToolRegistryAndScopedContext();
  scenarioUniversalAiProviderConfigs();
  await scenarioControllerAskAndExecuteAction();
}
