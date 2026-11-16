import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_assistant/vrlizate_assistant.dart';

class _TestNeomageBridge implements VrNeomageAgentBridge {
  Map<String, Object?>? lastPayload;
  Map<String, Object?> nextResponse = const <String, Object?>{};
  int disposals = 0;

  @override
  Future<Map<String, Object?>> sendSpatialQuery(
    Map<String, Object?> payload,
  ) async {
    lastPayload = payload;
    return nextResponse;
  }

  @override
  void dispose() {
    disposals++;
  }
}

VrAssistantContext _sampleContext() => VrAssistantContext(
  experienceId: 'plaza_vr',
  title: 'Plaza Neom',
  details: const <String, Object?>{
    'room': 'lobby',
    'portals': <String>['cinema', 'studio'],
  },
  allowedActions: const <String>{'openRoom'},
);

Uint8List _samplePng() =>
    Uint8List.fromList(const <int>[137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]);

void main() {
  group('VrAssistantToolRegistry', () {
    test(
      'registers tools, builds schemas, validates and executes actions',
      () async {
        String? openedRoom;
        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[
            VrAssistantToolDefinition(
              name: 'openRoom',
              description: 'Opens a VR room by ID.',
              parameterSchema: const <String, Object?>{
                'type': 'object',
                'properties': <String, Object?>{
                  'room': <String, Object?>{'type': 'string'},
                },
                'required': <String>['room'],
              },
              handler: (args) {
                openedRoom = args['room'] as String?;
                return 'opened:$openedRoom';
              },
            ),
            VrAssistantToolDefinition(
              name: 'muteAudio',
              description: 'Mutes spatial audio.',
              handler: (_) => 'muted',
            ),
          ],
        );

        expect(registry.contains('openRoom'), isTrue);
        expect(registry.allowedActions, <String>{'openRoom', 'muteAudio'});

        final openAiTools = registry.toOpenAiTools(
          allowedActions: const <String>{'openRoom'},
        );
        expect(openAiTools, hasLength(1));
        expect(openAiTools.single['type'], 'function');

        final neomageTools = registry.toNeomageTools(
          allowedActions: const <String>{'openRoom'},
        );
        expect(neomageTools, hasLength(1));
        expect(neomageTools.single['name'], 'openRoom');
        expect(
          neomageTools.single['input_schema'],
          isA<Map<String, Object?>>(),
        );

        final allowedReply = VrAssistantReply(
          text: 'Abriendo cine',
          action: 'openRoom',
          arguments: const <String, Object?>{'room': 'cinema'},
        );
        expect(
          registry.isActionAllowed(
            allowedReply,
            allowedActions: const <String>{'openRoom'},
          ),
          isTrue,
        );
        final result = await registry.executeReplyAction(
          allowedReply,
          allowedActions: const <String>{'openRoom'},
        );
        expect(result, 'opened:cinema');
        expect(openedRoom, 'cinema');

        final forbiddenReply = VrAssistantReply(
          text: 'Silenciando',
          action: 'muteAudio',
        );
        expect(
          registry.isActionAllowed(
            forbiddenReply,
            allowedActions: const <String>{'openRoom'},
          ),
          isFalse,
        );
        expect(
          () => registry.executeReplyAction(
            forbiddenReply,
            allowedActions: const <String>{'openRoom'},
          ),
          throwsStateError,
        );
      },
    );

    test(
      'enrichContext intersects scope, empty allowlist exposes zero tools, and parameterSchema blocks invalid arguments (A04)',
      () async {
        var invoked = false;
        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[
            VrAssistantToolDefinition(
              name: 'openRoom',
              description: 'Navigate',
              parameterSchema: const <String, Object?>{
                'type': 'object',
                'properties': <String, Object?>{
                  'room': <String, Object?>{'type': 'string', 'minLength': 1},
                },
                'required': <String>['room'],
                'additionalProperties': false,
              },
              handler: (args) => args['room'],
            ),
            VrAssistantToolDefinition(
              name: 'publishPost',
              description: 'Write social post',
              parameterSchema: const <String, Object?>{
                'type': 'object',
                'properties': <String, Object?>{
                  'text': <String, Object?>{'type': 'string'},
                },
                'required': <String>['text'],
              },
              handler: (args) {
                invoked = true;
                return args;
              },
            ),
          ],
        );

        final readOnlyCtx = VrAssistantContext(
          experienceId: 'public',
          title: 'Read only room',
          allowedActions: const <String>{'openRoom', 'unregisteredAction'},
        );
        expect(
          registry.enrichContext(readOnlyCtx).allowedActions,
          const <String>{'openRoom'},
        );

        final emptyCtx = VrAssistantContext(
          experienceId: 'public',
          title: 'Locked room',
        );
        expect(registry.enrichContext(emptyCtx).allowedActions, isEmpty);
        expect(
          registry.resolveTools(allowedActions: const <String>{}),
          isEmpty,
        );
        expect(registry.resolveTools(), isEmpty);

        // Default execution without explicit allowedActions fails closed.
        await expectLater(
          registry.executeReplyAction(
            VrAssistantReply(
              text: 'ok',
              action: 'publishPost',
              arguments: const <String, Object?>{'text': 'hola'},
            ),
          ),
          throwsStateError,
        );
        expect(invoked, isFalse);

        // Even when allowedActions permits publishPost, wrong argument type (int vs string) throws FormatException.
        await expectLater(
          registry.executeReplyAction(
            VrAssistantReply(
              text: 'ok',
              action: 'publishPost',
              arguments: const <String, Object?>{'text': 42},
            ),
            allowedActions: const <String>{'publishPost'},
          ),
          throwsFormatException,
        );
        expect(invoked, isFalse);

        // Missing required key or undeclared additional property when additionalProperties=false is rejected.
        await expectLater(
          registry.executeReplyAction(
            VrAssistantReply(
              text: 'ok',
              action: 'openRoom',
              arguments: const <String, Object?>{},
            ),
            allowedActions: const <String>{'openRoom'},
          ),
          throwsFormatException,
        );
        await expectLater(
          registry.executeReplyAction(
            VrAssistantReply(
              text: 'ok',
              action: 'openRoom',
              arguments: const <String, Object?>{
                'room': 'cinema',
                'injectedFlag': true,
              },
            ),
            allowedActions: const <String>{'openRoom'},
          ),
          throwsFormatException,
        );
      },
    );

    test(
      'rejects unsupported JSON Schema keywords fail-closed and validates nested properties, items, enum, and bounds (ASSIST-SCHEMA-038)',
      () async {
        // Unsupported validation keywords (pattern, oneOf, $ref) must fail closed on tool construction.
        expect(
          () => VrAssistantToolDefinition(
            name: 'unsafePatternTool',
            description: 'Uses unsupported pattern keyword',
            parameterSchema: const <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'room': <String, Object?>{
                  'type': 'string',
                  'pattern': '^safe\$',
                },
              },
            },
          ),
          throwsArgumentError,
        );
        expect(
          () => VrAssistantToolDefinition(
            name: 'unsafeOneOfTool',
            description: 'Uses unsupported oneOf keyword',
            parameterSchema: const <String, Object?>{
              'oneOf': <Object?>[
                <String, Object?>{'type': 'object'},
              ],
            },
          ),
          throwsArgumentError,
        );
        expect(
          () => VrAssistantToolDefinition(
            name: 'invertedBoundsTool',
            description: 'minLength > maxLength',
            parameterSchema: const <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'code': <String, Object?>{
                  'type': 'string',
                  'minLength': 8,
                  'maxLength': 3,
                },
              },
            },
          ),
          throwsArgumentError,
        );

        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[
            VrAssistantToolDefinition(
              name: 'configureStage',
              description: 'Configures nested spatial stage parameters',
              parameterSchema: const <String, Object?>{
                'type': 'object',
                'required': <String>['mode', 'gain', 'tags', 'pose'],
                'additionalProperties': <String, Object?>{'type': 'boolean'},
                'properties': <String, Object?>{
                  'mode': <String, Object?>{
                    'type': 'string',
                    'enum': <String>['cinema', 'studio'],
                  },
                  'gain': <String, Object?>{
                    'type': 'number',
                    'minimum': 0.0,
                    'maximum': 2.0,
                  },
                  'tags': <String, Object?>{
                    'type': 'array',
                    'minItems': 1,
                    'maxItems': 3,
                    'items': <String, Object?>{
                      'type': 'string',
                      'minLength': 2,
                      'maxLength': 10,
                    },
                  },
                  'pose': <String, Object?>{
                    'type': 'object',
                    'required': <String>['seat'],
                    'additionalProperties': false,
                    'properties': <String, Object?>{
                      'seat': <String, Object?>{
                        'type': 'integer',
                        'minimum': 1,
                        'maximum': 12,
                      },
                    },
                  },
                },
              },
              handler: (args) => args['mode'],
            ),
          ],
        );

        final validReply = VrAssistantReply(
          text: 'ok',
          action: 'configureStage',
          arguments: const <String, Object?>{
            'mode': 'cinema',
            'gain': 1.25,
            'tags': <String>['vr', 'hdr'],
            'pose': <String, Object?>{'seat': 4},
            'hdrFlag': true,
          },
        );
        expect(
          await registry.executeReplyAction(
            validReply,
            allowedActions: const <String>{'configureStage'},
          ),
          'cinema',
        );

        for (final badArgs in <Map<String, Object?>>[
          // Invalid enum value
          <String, Object?>{
            'mode': 'lobby',
            'gain': 1.0,
            'tags': <String>['vr'],
            'pose': <String, Object?>{'seat': 1},
          },
          // Numeric bound exceeded
          <String, Object?>{
            'mode': 'cinema',
            'gain': 2.5,
            'tags': <String>['vr'],
            'pose': <String, Object?>{'seat': 1},
          },
          // Array item violates maxLength
          <String, Object?>{
            'mode': 'cinema',
            'gain': 1.0,
            'tags': <String>['this_tag_is_too_long'],
            'pose': <String, Object?>{'seat': 1},
          },
          // Nested object extra property when additionalProperties == false
          <String, Object?>{
            'mode': 'cinema',
            'gain': 1.0,
            'tags': <String>['vr'],
            'pose': <String, Object?>{'seat': 1, 'extra': 2},
          },
          // Root additionalProperties schema expects boolean, given string
          <String, Object?>{
            'mode': 'cinema',
            'gain': 1.0,
            'tags': <String>['vr'],
            'pose': <String, Object?>{'seat': 1},
            'hdrFlag': 'not-a-bool',
          },
        ]) {
          await expectLater(
            registry.executeReplyAction(
              VrAssistantReply(
                text: 'bad',
                action: 'configureStage',
                arguments: badArgs,
              ),
              allowedActions: const <String>{'configureStage'},
            ),
            throwsFormatException,
          );
        }
      },
    );

    test(
      'matches composite Map/List/numeric enum structurally and counts Unicode code points for minLength/maxLength (ASSIST-ENUM-042, ASSIST-UNICODE-042)',
      () async {
        // Explicit $ref rejection, cyclic/over-depth rejection, and post-construction input mutation immunity.
        expect(
          () => VrAssistantToolDefinition(
            name: 'unsafeRefTool',
            description: 'Uses unsupported \$ref keyword',
            parameterSchema: const <String, Object?>{
              r'$ref': r'#/$defs/StagePose',
            },
          ),
          throwsArgumentError,
        );

        final cyclic = <String, Object?>{'type': 'object'};
        cyclic['properties'] = <String, Object?>{'self': cyclic};
        expect(
          () => VrAssistantToolDefinition(
            name: 'cyclicSchemaTool',
            description: 'Cyclic schema exceeds maxContextDepth',
            parameterSchema: cyclic,
          ),
          throwsArgumentError,
        );

        final mutableSchema = <String, Object?>{
          'type': 'object',
          'required': <String>['pose', 'badge', 'items', 'level'],
          'additionalProperties': false,
          'properties': <String, Object?>{
            'pose': <String, Object?>{
              'type': 'object',
              'enum': <Object?>[
                <String, Object?>{
                  'seat': 1,
                  'angles': <Object?>[0, 1.5],
                },
                <String, Object?>{
                  'seat': 2,
                  'angles': <Object?>[90.0, 0.0],
                },
              ],
            },
            'badge': <String, Object?>{
              'type': 'string',
              'minLength': 1,
              'maxLength': 1,
            },
            'label2': <String, Object?>{
              'type': 'string',
              'minLength': 2,
              'maxLength': 3,
            },
            'items': <String, Object?>{
              'type': 'array',
              'minItems': 2,
              'maxItems': 3,
              'items': <String, Object?>{'type': 'integer'},
            },
            'level': <String, Object?>{
              'type': 'number',
              'minimum': 0.5,
              'maximum': 2.0,
              'enum': <Object?>[1, 1.5],
            },
          },
        };

        final tool = VrAssistantToolDefinition(
          name: 'applyPreset',
          description: 'Applies composite preset with emoji badge',
          parameterSchema: mutableSchema,
          handler: (args) => (args['pose'] as Map<String, Object?>)['seat'],
        );

        // Mutating the caller's map after construction must not alter the frozen schema.
        mutableSchema['pattern'] = '^injected\$';
        (mutableSchema['properties']! as Map<String, Object?>)['injected'] =
            <String, Object?>{'pattern': '^bad\$'};
        expect(tool.parameterSchema.containsKey('pattern'), isFalse);

        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[tool],
        );

        // Distinct Map/List instances + numeric 1.0 == 1 + Astral emoji '😀' (UTF-16 length 2, Unicode code points 1).
        final validReply = VrAssistantReply(
          text: 'preset applied',
          action: 'applyPreset',
          arguments: <String, Object?>{
            'pose': <String, Object?>{
              'angles': <Object?>[0.0, 1.5],
              'seat': 1,
            },
            'badge': '😀',
            'label2': '😀a',
            'items': <int>[10, 20],
            'level': 1.0,
          },
        );
        expect(
          await registry.executeReplyAction(
            validReply,
            allowedActions: const <String>{'applyPreset'},
          ),
          1,
        );

        // Rejects: non-matching composite enum, single emoji '😀' against minLength: 2,
        // two emojis '😀😀' against maxLength: 1, unpaired UTF-16 surrogate, minItems violation, and minimum violation.
        final unpairedSurrogate = String.fromCharCode(0xD800);
        for (final invalidArgs in <Map<String, Object?>>[
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 3,
              'angles': <Object?>[0, 1.5],
            },
            'badge': '😀',
            'items': <int>[10, 20],
            'level': 1.0,
          },
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 1,
              'angles': <Object?>[0, 1.5],
            },
            'badge': '😀',
            'label2':
                '😀', // 1 code point < minLength 2 (even though UTF-16 length == 2)
            'items': <int>[10, 20],
            'level': 1.0,
          },
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 1,
              'angles': <Object?>[0, 1.5],
            },
            'badge': '😀😀', // 2 code points > maxLength 1
            'items': <int>[10, 20],
            'level': 1.0,
          },
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 1,
              'angles': <Object?>[0, 1.5],
            },
            'badge': unpairedSurrogate, // ill-formed unpaired UTF-16 surrogate
            'items': <int>[10, 20],
            'level': 1.0,
          },
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 1,
              'angles': <Object?>[0, 1.5],
            },
            'badge': '😀',
            'items': <int>[10], // length 1 < minItems 2
            'level': 1.0,
          },
          <String, Object?>{
            'pose': <String, Object?>{
              'seat': 1,
              'angles': <Object?>[0, 1.5],
            },
            'badge': '😀',
            'items': <int>[10, 20],
            'level': 0.25, // < minimum 0.5
          },
        ]) {
          await expectLater(
            registry.executeReplyAction(
              VrAssistantReply(
                text: 'invalid',
                action: 'applyPreset',
                arguments: invalidArgs,
              ),
              allowedActions: const <String>{'applyPreset'},
            ),
            throwsFormatException,
          );
        }
      },
    );
  });

  group('VrUniversalAiProvider', () {
    test(
      'formats OpenAI request with multimodal PNG snapshot and parses tool_calls',
      () async {
        Uri? capturedUri;
        Map<String, String>? capturedHeaders;
        Map<String, Object?>? capturedBody;

        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[
            VrAssistantToolDefinition(
              name: 'openRoom',
              description: 'Opens a VR room.',
            ),
          ],
        );

        final provider = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test-openai',
            modelId: 'gpt-4o-mini',
          ),
          toolRegistry: registry,
          httpHandler: (uri, headers, body) async {
            capturedUri = uri;
            capturedHeaders = headers;
            capturedBody = jsonDecode(body) as Map<String, Object?>;
            return (
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'choices': <Object?>[
                  <String, Object?>{
                    'message': <String, Object?>{
                      'content': 'Te llevo al cine.',
                      'tool_calls': <Object?>[
                        <String, Object?>{
                          'type': 'function',
                          'function': <String, Object?>{
                            'name': 'openRoom',
                            'arguments': jsonEncode(<String, Object?>{
                              'room': 'cinema',
                            }),
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            );
          },
        );
        addTearDown(provider.dispose);

        final png = _samplePng();
        final reply = await provider.respond(
          VrAssistantRequest(
            text: 'Llévame al cine',
            context: _sampleContext(),
            imageBytes: png,
            imageMimeType: VrAssistantConstants.mimePng,
          ),
        );

        expect(
          capturedUri.toString(),
          VrAssistantConstants.defaultOpenAiEndpoint,
        );
        expect(
          capturedHeaders![VrAssistantConstants.headerAuthorization],
          'Bearer sk-test-openai',
        );
        expect(capturedBody!['model'], 'gpt-4o-mini');
        expect(capturedBody!['tools'], isA<List<Object?>>());

        final messages = capturedBody!['messages']! as List<Object?>;
        final userMessage = messages.last as Map<String, Object?>;
        final userContent = userMessage['content']! as List<Object?>;
        final imagePart = userContent.last as Map<String, Object?>;
        expect(imagePart['type'], 'image_url');
        final imageUrl =
            (imagePart['image_url']! as Map<String, Object?>)['url']! as String;
        expect(imageUrl, 'data:image/png;base64,${base64Encode(png)}');

        expect(reply.isError, isFalse);
        expect(reply.text, 'Te llevo al cine.');
        expect(reply.action, 'openRoom');
        expect(reply.arguments, const <String, Object?>{'room': 'cinema'});
      },
    );

    test(
      'formats Gemini request with inlineData snapshot and parses functionCall',
      () async {
        Uri? capturedUri;
        Map<String, String>? capturedHeaders;
        Map<String, Object?>? capturedBody;

        final provider = VrUniversalAiProvider(
          config: VrAiProviderConfig.gemini(
            apiKey: 'gem-key-123',
            modelId: 'gemini-2.5-flash',
          ),
          httpHandler: (uri, headers, body) async {
            capturedUri = uri;
            capturedHeaders = headers;
            capturedBody = jsonDecode(body) as Map<String, Object?>;
            return (
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'candidates': <Object?>[
                  <String, Object?>{
                    'content': <String, Object?>{
                      'parts': <Object?>[
                        <String, Object?>{'text': 'Veo la entrada al estudio.'},
                        <String, Object?>{
                          'functionCall': <String, Object?>{
                            'name': 'openRoom',
                            'args': <String, Object?>{'room': 'studio'},
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            );
          },
        );
        addTearDown(provider.dispose);

        final png = _samplePng();
        final reply = await provider.respond(
          VrAssistantRequest(
            text: '¿Qué tengo enfrente?',
            context: _sampleContext(),
            imageBytes: png,
            imageMimeType: VrAssistantConstants.mimePng,
          ),
        );

        expect(capturedUri!.queryParameters['key'], 'gem-key-123');
        expect(
          capturedHeaders![VrAssistantConstants.headerGeminiApiKey],
          'gem-key-123',
        );
        final contents = capturedBody!['contents']! as List<Object?>;
        final parts =
            (contents.single as Map<String, Object?>)['parts']!
                as List<Object?>;
        final inlineData =
            (parts.last as Map<String, Object?>)['inlineData']!
                as Map<String, Object?>;
        expect(inlineData['mimeType'], 'image/png');
        expect(inlineData['data'], base64Encode(png));

        expect(reply.isError, isFalse);
        expect(reply.text, 'Veo la entrada al estudio.');
        expect(reply.action, 'openRoom');
        expect(reply.arguments, const <String, Object?>{'room': 'studio'});
      },
    );

    test(
      'formats Anthropic request with base64 image block and parses tool_use',
      () async {
        Map<String, String>? capturedHeaders;
        Map<String, Object?>? capturedBody;

        final provider = VrUniversalAiProvider(
          config: VrAiProviderConfig.anthropic(apiKey: 'ant-key-999'),
          httpHandler: (uri, headers, body) async {
            capturedHeaders = headers;
            capturedBody = jsonDecode(body) as Map<String, Object?>;
            return (
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'content': <Object?>[
                  <String, Object?>{
                    'type': 'text',
                    'text': 'Abriendo la sala solicitada.',
                  },
                  <String, Object?>{
                    'type': 'tool_use',
                    'id': 'toolu_01',
                    'name': 'openRoom',
                    'input': <String, Object?>{'room': 'cinema'},
                  },
                ],
              }),
            );
          },
        );
        addTearDown(provider.dispose);

        final png = _samplePng();
        final reply = await provider.respond(
          VrAssistantRequest(
            text: 'Abre el cine',
            context: _sampleContext(),
            imageBytes: png,
            imageMimeType: VrAssistantConstants.mimePng,
          ),
        );

        expect(
          capturedHeaders![VrAssistantConstants.headerAnthropicApiKey],
          'ant-key-999',
        );
        expect(
          capturedHeaders![VrAssistantConstants.headerAnthropicVersion],
          VrAssistantConstants.defaultAnthropicVersion,
        );
        final messages = capturedBody!['messages']! as List<Object?>;
        final content =
            (messages.single as Map<String, Object?>)['content']!
                as List<Object?>;
        final imageBlock = content.first as Map<String, Object?>;
        expect(imageBlock['type'], 'image');
        final source = imageBlock['source']! as Map<String, Object?>;
        expect(source['type'], 'base64');
        expect(source['media_type'], 'image/png');
        expect(source['data'], base64Encode(png));

        expect(reply.isError, isFalse);
        expect(reply.text, 'Abriendo la sala solicitada.');
        expect(reply.action, 'openRoom');
        expect(reply.arguments, const <String, Object?>{'room': 'cinema'});
      },
    );

    test(
      'formats Ollama request with images array and parses JSON structured reply',
      () async {
        Map<String, Object?>? capturedBody;

        final provider = VrUniversalAiProvider(
          config: VrAiProviderConfig.ollama(modelId: 'llama3.2-vision'),
          httpHandler: (uri, headers, body) async {
            capturedBody = jsonDecode(body) as Map<String, Object?>;
            return (
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'message': <String, Object?>{
                  'role': 'assistant',
                  'content':
                      '```json\n{"text":"Entrando al cine","action":"openRoom","arguments":{"room":"cinema"}}\n```',
                },
              }),
            );
          },
        );
        addTearDown(provider.dispose);

        final png = _samplePng();
        final reply = await provider.respond(
          VrAssistantRequest(
            text: 'Entrar al cine',
            context: _sampleContext(),
            imageBytes: png,
            imageMimeType: VrAssistantConstants.mimePng,
          ),
        );

        expect(capturedBody!['model'], 'llama3.2-vision');
        expect(capturedBody!['stream'], isFalse);
        final messages = capturedBody!['messages']! as List<Object?>;
        final userMessage = messages.last as Map<String, Object?>;
        expect(userMessage['images'], <String>[base64Encode(png)]);

        expect(reply.isError, isFalse);
        expect(reply.text, 'Entrando al cine');
        expect(reply.action, 'openRoom');
        expect(reply.arguments, const <String, Object?>{'room': 'cinema'});
      },
    );

    test(
      'aborts oversized chunked responses and stalled HTTP servers releasing controller.busy (A10)',
      () async {
        // 1. Oversized / endless response stream server (> maxResponseBytes = 2048)
        final oversizedServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(() => oversizedServer.close(force: true));
        oversizedServer.listen((req) async {
          await req.drain<void>();
          req.response.statusCode = 200;
          req.response.bufferOutput = false;
          final chunk = List<int>.filled(1024, 65);
          for (var i = 0; i < 16; i++) {
            try {
              req.response.add(chunk);
              await req.response.flush();
            } catch (_) {
              break;
            }
          }
          try {
            await req.response.close();
          } catch (_) {}
        });

        final boundedProvider = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            endpointUrl:
                'http://${oversizedServer.address.address}:${oversizedServer.port}/chat',
            modelId: 'test-model',
          ),
          maxResponseBytes: 2048,
          httpTimeout: const Duration(seconds: 2),
        );
        addTearDown(boundedProvider.dispose);

        final overReply = await boundedProvider.respond(
          VrAssistantRequest(text: 'Hola', context: _sampleContext()),
        );
        expect(overReply.isError, isTrue);

        // 2. Stalled / never-finishing HTTP server aborted on controller timeout -> busy returns to false!
        final stalledServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final serverDone = Completer<void>();
        addTearDown(() async {
          if (!serverDone.isCompleted) serverDone.complete();
          await stalledServer.close(force: true);
        });
        stalledServer.listen((req) async {
          await req.drain<void>();
          req.response.statusCode = 200;
          req.response.bufferOutput = false;
          req.response.add(utf8.encode('{"choices":['));
          try {
            await req.response.flush();
            await serverDone.future;
          } catch (_) {}
        });

        final slowProvider = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            endpointUrl:
                'http://${stalledServer.address.address}:${stalledServer.port}/chat',
            modelId: 'test-model',
          ),
          httpTimeout: const Duration(seconds: 10),
        );
        final controller = VrAssistantController(
          provider: slowProvider,
          requestTimeout: const Duration(milliseconds: 120),
        );
        addTearDown(controller.dispose);

        final timeoutReply = await controller.ask(
          'Consulta lenta',
          context: _sampleContext(),
        );
        expect(timeoutReply, isNotNull);
        expect(timeoutReply!.isError, isTrue);
        // Allow socket abort microtasks to settle; controller.busy must release cleanly!
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(controller.busy, isFalse);
      },
    );

    test(
      'enforces maxResponseBytes, httpTimeout, and abortInFlight unblocking on custom httpHandler (ASSIST-CUSTOM-038)',
      () async {
        // 1. Custom httpHandler returning body > maxResponseBytes fails closed before parsing.
        final oversizedCustom = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test',
            modelId: 'gpt-4o-mini',
          ),
          maxResponseBytes: 128,
          httpHandler: (uri, headers, body) async => (
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{'content': 'X' * 512},
                },
              ],
            }),
          ),
        );
        addTearDown(oversizedCustom.dispose);

        final overReply = await oversizedCustom.respond(
          VrAssistantRequest(text: 'Hola', context: _sampleContext()),
        );
        expect(overReply.isError, isTrue);

        // 2. Stalled custom httpHandler unblocks on httpTimeout and fires onAbortCustomHttp.
        var customAborts = 0;
        final neverCompleter = Completer<({int statusCode, String body})>();
        final stalledCustom = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test',
            modelId: 'gpt-4o-mini',
          ),
          httpTimeout: const Duration(milliseconds: 80),
          onAbortCustomHttp: () {
            customAborts++;
          },
          httpHandler: (uri, headers, body) => neverCompleter.future,
        );
        addTearDown(stalledCustom.dispose);

        final stalledReply = await stalledCustom.respond(
          VrAssistantRequest(text: 'Hola', context: _sampleContext()),
        );
        expect(stalledReply.isError, isTrue);
        expect(customAborts, 1);

        // 3. Explicit controller.cancel() aborts custom httpHandler in flight and releases busy.
        var cancelAborts = 0;
        final cancelPending = Completer<({int statusCode, String body})>();
        final cancellableCustom = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test',
            modelId: 'gpt-4o-mini',
          ),
          httpTimeout: const Duration(seconds: 10),
          onAbortCustomHttp: () {
            cancelAborts++;
          },
          httpHandler: (uri, headers, body) => cancelPending.future,
        );
        final controller = VrAssistantController(
          provider: cancellableCustom,
          requestTimeout: const Duration(seconds: 10),
        );
        addTearDown(controller.dispose);

        final askFuture = controller.ask(
          'Cancélame',
          context: _sampleContext(),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(controller.busy, isTrue);
        controller.cancel();
        final cancelledReply = await askFuture;
        expect(cancelledReply, isNull);
        expect(cancelAborts, 1);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(controller.busy, isFalse);

        // 4. Multibyte UTF-8 body whose String.length <= maxResponseBytes but UTF-8 bytes > maxResponseBytes fails closed.
        final multibyteBody = jsonEncode(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'message': <String, Object?>{'content': '😀' * 30},
            },
          ],
        });
        expect(multibyteBody.length, lessThan(140));
        final multibyteProvider = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test',
            modelId: 'gpt-4o-mini',
          ),
          maxResponseBytes: 140,
          httpHandler: (uri, headers, body) async =>
              (statusCode: 200, body: multibyteBody),
        );
        addTearDown(multibyteProvider.dispose);
        final multibyteReply = await multibyteProvider.respond(
          VrAssistantRequest(text: 'Emoji', context: _sampleContext()),
        );
        expect(multibyteReply.isError, isTrue);

        // 5. Direct provider.dispose() unblocks in-flight custom call even if onAbortCustomHttp throws and late response arrives.
        final disposeCompleter = Completer<({int statusCode, String body})>();
        final disposableCustom = VrUniversalAiProvider(
          config: VrAiProviderConfig.openAi(
            apiKey: 'sk-test',
            modelId: 'gpt-4o-mini',
          ),
          httpTimeout: const Duration(seconds: 10),
          onAbortCustomHttp: () {
            throw StateError('hook failure tolerated');
          },
          httpHandler: (uri, headers, body) => disposeCompleter.future,
        );
        final disposeFuture = disposableCustom.respond(
          VrAssistantRequest(text: 'Dispose me', context: _sampleContext()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        disposableCustom.dispose();
        final disposedReply = await disposeFuture;
        expect(disposedReply.isError, isTrue);
        // Completing the orphaned completer later must be a safe no-op.
        disposeCompleter.complete((statusCode: 200, body: multibyteBody));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      },
    );
  });

  group('VrNeomageAssistantProvider', () {
    test(
      'bridges spatial context, tools, and image snapshot into Neomage format and executes tool via controller',
      () async {
        final bridge = _TestNeomageBridge()
          ..nextResponse = <String, Object?>{
            'role': 'assistant',
            'content': <Object?>[
              <String, Object?>{
                'type': 'text',
                'text': 'Neomage te lleva al estudio.',
              },
              <String, Object?>{
                'type': 'tool_use',
                'id': 'neomage_call_1',
                'name': 'openRoom',
                'input': <String, Object?>{'room': 'studio'},
              },
            ],
          };

        String? executedRoom;
        final registry = VrAssistantToolRegistry(
          initialTools: <VrAssistantToolDefinition>[
            VrAssistantToolDefinition(
              name: 'openRoom',
              description: 'Opens a VR room.',
              handler: (args) {
                executedRoom = args['room'] as String?;
                return executedRoom;
              },
            ),
          ],
        );

        final provider = VrNeomageAssistantProvider(
          bridge: bridge,
          toolRegistry: registry,
          disposeBridge: true,
        );
        final controller = VrAssistantController(
          provider: provider,
          toolRegistry: registry,
        );

        final png = _samplePng();
        final reply = await controller.ask(
          'Vamos al estudio',
          context: _sampleContext(),
          includeImage: true,
          capture: () async => png,
        );

        expect(reply, isNotNull);
        expect(reply!.isError, isFalse);
        expect(reply.text, 'Neomage te lleva al estudio.');
        expect(reply.action, 'openRoom');
        expect(reply.arguments, const <String, Object?>{'room': 'studio'});
        expect(controller.state, VrAssistantState.responding);

        final payload = bridge.lastPayload!;
        expect(payload['model'], VrAssistantConstants.defaultNeomageModel);
        expect(payload['tools'], isA<List<Object?>>());
        final messages = payload['messages']! as List<Object?>;
        final userMessage = messages.single as Map<String, Object?>;
        final blocks = userMessage['content']! as List<Object?>;
        expect(blocks, hasLength(2));
        expect((blocks.last as Map<String, Object?>)['type'], 'image');

        final actionResult = await controller.executeLastAction(
          allowedActions: const <String>{'openRoom'},
        );
        expect(actionResult, 'studio');
        expect(executedRoom, 'studio');
        expect(controller.state, VrAssistantState.responding);

        controller.dispose();
        expect(bridge.disposals, 1);
      },
    );
  });
}
