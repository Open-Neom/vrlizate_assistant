# vrlizate_assistant

![Arquitectura de vrlizate_assistant](doc/overview.png)

Copiloto espacial contextual y agnóstico de modelo IA para el **VRlizate SDK** (`v1.0.0`): captura opcional del ojo izquierdo en estéreo, registro seguro de herramientas tipadas con validación JSON Schema, integración directa con **`neomage`** y proveedor universal compatible con **Google Gemini, OpenAI, Anthropic Claude, Ollama local, Groq y DeepSeek**.

> Versión actual: **1.0.0**. Consulta [CHANGELOG.md](CHANGELOG.md). No amarra tu app a una sola nube ni incrusta motores pesados de ASR/TTS en el SDK.

---

## ¿Qué resuelve y cuándo usarlo?

- **Asistente manos libres dentro del visor:** el usuario pregunta sobre lo que está viendo (texto o voz inyectada por el host) junto con una captura monocular de la escena (`VrAssistantSurface`) y recibe una respuesta guiada o una acción lista para confirmar.
- **Herramientas espaciales seguras por defecto (`VrAssistantToolRegistry`):** cada pantalla declara su conjunto exacto de `allowedActions` (p. ej. `{'openRoom', 'recenter'}`); cualquier herramienta o parámetro fuera del esquema JSON permitido se rechaza de forma cerrada.
- **Cambia de LLM en una línea (`VrAiProviderConfig`):** pasa de `VrAiProviderConfig.gemini(...)` a `.openAi(...)`, `.anthropic(...)`, `.ollama(...)` (local/offline) o a tu propio agente vía `VrNeomageAssistantProvider`.
- **Cancelable y acotado en red:** respeta timeouts por defecto (captura 3 s, consulta 30 s), aborta sockets HTTP inmediatamente ante `cancel()` o `dispose()`, y limita payloads (preguntas ≤ 4000 chars / 16 KiB, capturas PNG/JPEG ≤ 4 MiB, respuestas ≤ 1 MiB).

---

## Instalación

```yaml
dependencies:
  vrlizate_assistant: ^1.0.0
```

---

## Ejemplos de implementación

Consulta los 3 escenarios completos y ejecutables en [example/vrlizate_assistant_example.dart](example/vrlizate_assistant_example.dart).

### 1. Registrar herramientas espaciales con JSON Schema estricto

```dart
import 'package:vrlizate_assistant/vrlizate_assistant.dart';

final tools = VrAssistantToolRegistry(
  initialTools: [
    VrAssistantToolDefinition(
      name: 'openRoom',
      description: 'Abre una sala espacial por su identificador.',
      parameterSchema: const {
        'type': 'object',
        'properties': {
          'room': {'type': 'string', 'enum': ['cinema', 'arcade', 'observatory']},
        },
        'required': ['room'],
        'additionalProperties': false,
      },
      handler: (args) async => 'Opened ${args['room']}',
    ),
  ],
);
```

### 2. Conectar un proveedor universal (Gemini, OpenAI, Claude u Ollama) o `neomage`

```dart
// Opción A: Proveedor universal (cambia solo el preset .gemini / .openAi / .anthropic / .ollama)
final provider = VrUniversalAiProvider(
  config: VrAiProviderConfig.gemini(apiKey: '<GEMINI_API_KEY>'),
  toolRegistry: tools,
);

// Opción B: Agente propio o motor agéntico neomage
final neomageProvider = VrNeomageAssistantProvider(
  toolRegistry: tools,
  onQuery: (payload) async => await runMyAgent(payload),
);
```

### 3. Consultar con captura visual del visor y ejecutar la acción propuesta

```dart
final captures = VrAssistantCaptureController();
final assistant = VrAssistantController(provider: provider, toolRegistry: tools);

final reply = await assistant.ask(
  '¿Qué puedo hacer aquí?',
  context: VrAssistantContext(
    experienceId: 'home',
    title: 'Plaza VRlizate',
    details: const {'room': 'lobby'},
    allowedActions: const {'openRoom'},
  ),
  capture: captures.capture,
  includeImage: true,
);

if (reply != null && reply.hasAction) {
  await assistant.executeLastAction(allowedActions: const {'openRoom'});
}
```

---

## API principal y garantías de seguridad

| Componente | Responsabilidad |
| --- | --- |
| `VrAssistantController` | Orquesta estado reactivo (`ChangeNotifier`), exclusión mutua de consultas, cancelación y ejecución única de `lastReply`. |
| `VrAssistantToolRegistry` & `VrAssistantToolDefinition` | Intersección estricta con `allowedActions` (`{}` = 0 herramientas) y validación recursiva de JSON Schema acotado. |
| `VrUniversalAiProvider` & `VrAiProviderConfig` | Cliente HTTP cancelable (`maxResponseBytes` 1 MiB) para Gemini, OpenAI, Anthropic, Ollama y endpoints compatibles. |
| `VrNeomageAssistantProvider` & `VrNeomageAgentBridge` | Puente nativo para sesiones y agentes `neomage`. |
| `VrAssistantSurface` & `VrAssistantCaptureController` | Captura puntual del ojo izquierdo en estéreo (máx. 768 px, desregistro automático al desmontar o pasar a fondo). |

- **Subconjunto cerrado de JSON Schema (`VrAssistantConstants.supportedSchemaKeywords`):** soporta `type`, `title`, `description`, `properties`, `required`, `additionalProperties`, `enum`, `items`, `minLength`, `maxLength`, `minimum`, `maximum`, `minItems` y `maxItems`. Palabras clave fuera del subconjunto (como `$ref` o `oneOf`) se rechazan de forma cerrada (`ArgumentError`).

---

## Verificación

```sh
flutter pub get
flutter analyze
flutter test
```

## Licencia

Apache License 2.0 — consulta [LICENSE](LICENSE).
