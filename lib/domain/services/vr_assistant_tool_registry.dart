import 'dart:convert';

import '../../utils/constants/vr_assistant_constants.dart';
import '../../utils/constants/vr_assistant_translation_constants.dart';
import '../models/vr_assistant_context.dart';
import '../models/vr_assistant_reply.dart';
import '../models/vr_assistant_tool_definition.dart';

/// Registry for spatial tools and actions that an AI assistant or `neomage`
/// agent can propose and execute within a VRlizate experience.
///
/// Tool resolution and execution follow a **default-closed** policy:
/// - [enrichContext] intersects `context.allowedActions` with registered tools
///   (never escalating permissions or adding unrequested actions).
/// - [resolveTools] returns an empty list when `allowedActions` is `null` or
///   empty (`{}`).
/// - [isActionAllowed], [executeReplyAction], and [tryExecuteReplyAction]
///   require an explicit `allowedActions` allowlist containing the action AND
///   validate `reply.arguments` against the tool's `parameterSchema` before
///   invoking any handler.
class VrAssistantToolRegistry {
  VrAssistantToolRegistry({
    Iterable<VrAssistantToolDefinition> initialTools = const [],
  }) {
    for (final tool in initialTools) {
      register(tool);
    }
  }

  final Map<String, VrAssistantToolDefinition> _tools =
      <String, VrAssistantToolDefinition>{};

  /// Registers or replaces a spatial tool definition.
  void register(VrAssistantToolDefinition tool) {
    _tools[tool.name] = tool;
  }

  /// Unregisters a spatial tool by name.
  bool unregister(String name) => _tools.remove(name) != null;

  /// Clears all registered spatial tools.
  void clear() => _tools.clear();

  /// Looks up a spatial tool definition by [name].
  VrAssistantToolDefinition? get(String name) => _tools[name];

  /// Whether a tool with [name] is registered.
  bool contains(String name) => _tools.containsKey(name);

  /// Unmodifiable list of all registered tool definitions.
  List<VrAssistantToolDefinition> get tools =>
      List<VrAssistantToolDefinition>.unmodifiable(_tools.values);

  /// Unmodifiable set of all registered tool names.
  Set<String> get allowedActions => Set<String>.unmodifiable(_tools.keys);

  /// Returns a detached copy of [context] whose `allowedActions` is restricted
  /// to the intersection of `context.allowedActions` and currently registered
  /// tools.
  ///
  /// Never adds tools outside `context.allowedActions`; an empty allowlist
  /// remains empty (`{}`).
  VrAssistantContext enrichContext(VrAssistantContext context) =>
      VrAssistantContext(
        experienceId: context.experienceId,
        title: context.title,
        details: context.details,
        allowedActions: Set<String>.unmodifiable(
          context.allowedActions.where(_tools.containsKey),
        ),
      );

  /// Resolves registered tools explicitly permitted by [allowedActions].
  ///
  /// Returns an empty list when [allowedActions] is `null` or empty (`{}`).
  List<VrAssistantToolDefinition> resolveTools({Set<String>? allowedActions}) {
    if (allowedActions == null || allowedActions.isEmpty) {
      return const <VrAssistantToolDefinition>[];
    }
    return List<VrAssistantToolDefinition>.unmodifiable(
      _tools.values.where((tool) => allowedActions.contains(tool.name)),
    );
  }

  /// Converts active tools to `neomage` / Anthropic `ToolDefinition` maps.
  List<Map<String, Object?>> toNeomageTools({Set<String>? allowedActions}) =>
      List<Map<String, Object?>>.unmodifiable(
        resolveTools(
          allowedActions: allowedActions,
        ).map((tool) => tool.toNeomageToolMap()),
      );

  /// Converts active tools to OpenAI function tool maps.
  List<Map<String, Object?>> toOpenAiTools({Set<String>? allowedActions}) =>
      List<Map<String, Object?>>.unmodifiable(
        resolveTools(
          allowedActions: allowedActions,
        ).map((tool) => tool.toOpenAiToolMap()),
      );

  /// Converts active tools to Gemini `functionDeclarations` maps.
  List<Map<String, Object?>> toGeminiFunctionDeclarations({
    Set<String>? allowedActions,
  }) => List<Map<String, Object?>>.unmodifiable(
    resolveTools(
      allowedActions: allowedActions,
    ).map((tool) => tool.toGeminiFunctionDeclaration()),
  );

  /// Builds a concise prompt section describing available spatial tools.
  String buildPromptInstructions({Set<String>? allowedActions}) {
    final activeTools = resolveTools(allowedActions: allowedActions);
    if (activeTools.isEmpty) return '';
    final serialized = jsonEncode(
      activeTools
          .map(
            (tool) => <String, Object?>{
              VrAssistantConstants.keyName: tool.name,
              VrAssistantConstants.keyDescription: tool.description,
              VrAssistantConstants.keyParameters: tool.parameterSchema,
            },
          )
          .toList(growable: false),
    );
    return '${VrAssistantConstants.registeredToolsHeaderPrefix}$serialized';
  }

  /// Validates whether [arguments] conform to [tool.parameterSchema].
  bool areArgumentsValidForTool(
    VrAssistantToolDefinition tool,
    Map<String, Object?> arguments,
  ) {
    try {
      validateArgumentsForTool(tool, arguments);
      return true;
    } on FormatException {
      return false;
    } on ArgumentError {
      return false;
    }
  }

  /// Validates [arguments] against [tool.parameterSchema], throwing
  /// [FormatException] when required keys, property types, or schema bounds are
  /// violated.
  void validateArgumentsForTool(
    VrAssistantToolDefinition tool,
    Map<String, Object?> arguments,
  ) {
    final Map<String, Object?> snapshot;
    try {
      snapshot = VrAssistantContext.snapshotMap(arguments);
    } on ArgumentError {
      throw const FormatException(
        VrAssistantTranslationConstants.errorInvalidToolArguments,
      );
    }
    if (!_matchesSchema(snapshot, tool.parameterSchema, depth: 0)) {
      throw const FormatException(
        VrAssistantTranslationConstants.errorInvalidToolArguments,
      );
    }
  }

  /// Validates whether [reply.action] is registered, explicitly permitted by
  /// [allowedActions], and carries schema-valid [VrAssistantReply.arguments].
  bool isActionAllowed(VrAssistantReply reply, {Set<String>? allowedActions}) {
    final action = reply.action;
    if (action == null || action.isEmpty) return false;
    if (allowedActions == null || !allowedActions.contains(action)) {
      return false;
    }
    final tool = _tools[action];
    if (tool == null) return false;
    return areArgumentsValidForTool(tool, reply.arguments);
  }

  /// Validates and executes the tool proposed in [reply] under [allowedActions].
  ///
  /// Throws [StateError] if [allowedActions] is omitted/empty, does not permit
  /// [reply.action], or if the tool/handler is unavailable. Throws
  /// [FormatException] if [reply.arguments] violate `parameterSchema`.
  Future<Object?> executeReplyAction(
    VrAssistantReply reply, {
    Set<String>? allowedActions,
  }) async {
    final action = reply.action;
    if (action == null || action.isEmpty) {
      throw StateError(VrAssistantTranslationConstants.errorToolNotFound);
    }
    if (allowedActions == null || !allowedActions.contains(action)) {
      throw StateError(VrAssistantTranslationConstants.errorActionNotAllowed);
    }
    final tool = _tools[action];
    if (tool == null || tool.handler == null) {
      throw StateError(VrAssistantTranslationConstants.errorToolNotFound);
    }
    validateArgumentsForTool(tool, reply.arguments);
    final detachedArguments = VrAssistantContext.snapshotMap(reply.arguments);
    return await tool.handler!(detachedArguments);
  }

  /// Safely attempts to execute [reply.action], returning `true` when executed.
  Future<bool> tryExecuteReplyAction(
    VrAssistantReply reply, {
    Set<String>? allowedActions,
  }) async {
    if (!isActionAllowed(reply, allowedActions: allowedActions)) return false;
    final tool = _tools[reply.action!];
    if (tool?.handler == null) return false;
    final detachedArguments = VrAssistantContext.snapshotMap(reply.arguments);
    await tool!.handler!(detachedArguments);
    return true;
  }

  static bool _matchesSchema(
    Object? value,
    Map<String, Object?> schema, {
    required int depth,
  }) {
    if (depth > VrAssistantConstants.maxContextDepth) return false;
    if (!_isSupportedJsonValue(value)) return false;
    for (final key in schema.keys) {
      if (!VrAssistantConstants.supportedSchemaKeywords.contains(key)) {
        return false;
      }
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaEnum)) {
      final enumValues = schema[VrAssistantConstants.keySchemaEnum];
      if (enumValues is! List || enumValues.isEmpty) return false;
      var matchedEnum = false;
      for (final candidate in enumValues) {
        if (_jsonValuesEqual(candidate, value, depth: depth + 1)) {
          matchedEnum = true;
          break;
        }
      }
      if (!matchedEnum) return false;
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaType)) {
      final rawType = schema[VrAssistantConstants.keySchemaType];
      if (rawType is String) {
        if (!_matchesSingleType(value, rawType)) return false;
      } else if (rawType is List && rawType.isNotEmpty) {
        var matchedAny = false;
        for (final item in rawType) {
          if (item is! String) return false;
          if (_matchesSingleType(value, item)) {
            matchedAny = true;
          }
        }
        if (!matchedAny) return false;
      } else {
        return false;
      }
    }

    if (value is String) {
      final scalarLength = _unicodeScalarLength(value);
      if (scalarLength == null) return false;
      if (schema.containsKey(VrAssistantConstants.keySchemaMinLength)) {
        final minLen = schema[VrAssistantConstants.keySchemaMinLength];
        if (minLen is! int || scalarLength < minLen) return false;
      }
      if (schema.containsKey(VrAssistantConstants.keySchemaMaxLength)) {
        final maxLen = schema[VrAssistantConstants.keySchemaMaxLength];
        if (maxLen is! int || scalarLength > maxLen) return false;
      }
    } else if (value is num) {
      if (value is double && !value.isFinite) return false;
      if (schema.containsKey(VrAssistantConstants.keySchemaMinimum)) {
        final minVal = schema[VrAssistantConstants.keySchemaMinimum];
        if (minVal is! num || value < minVal) return false;
      }
      if (schema.containsKey(VrAssistantConstants.keySchemaMaximum)) {
        final maxVal = schema[VrAssistantConstants.keySchemaMaximum];
        if (maxVal is! num || value > maxVal) return false;
      }
    } else if (value is List) {
      if (schema.containsKey(VrAssistantConstants.keySchemaMinItems)) {
        final minItems = schema[VrAssistantConstants.keySchemaMinItems];
        if (minItems is! int || value.length < minItems) return false;
      }
      if (schema.containsKey(VrAssistantConstants.keySchemaMaxItems)) {
        final maxItems = schema[VrAssistantConstants.keySchemaMaxItems];
        if (maxItems is! int || value.length > maxItems) return false;
      }
      if (schema.containsKey(VrAssistantConstants.keySchemaItems)) {
        final itemsSchema = schema[VrAssistantConstants.keySchemaItems];
        final typedItemsSchema = itemsSchema is Map
            ? _strictStringKeyedMap(itemsSchema)
            : null;
        if (typedItemsSchema == null) return false;
        for (final element in value) {
          if (!_matchesSchema(element, typedItemsSchema, depth: depth + 1)) {
            return false;
          }
        }
      }
    } else if (value is Map) {
      if (schema.containsKey(VrAssistantConstants.keySchemaRequired)) {
        final requiredKeys = schema[VrAssistantConstants.keySchemaRequired];
        if (requiredKeys is! List) return false;
        for (final req in requiredKeys) {
          if (req is! String || !value.containsKey(req)) {
            return false;
          }
        }
      }

      Map<String, Object?>? props;
      if (schema.containsKey(VrAssistantConstants.keySchemaProperties)) {
        final rawProps = schema[VrAssistantConstants.keySchemaProperties];
        props = rawProps is Map ? _strictStringKeyedMap(rawProps) : null;
        if (props == null) return false;
      }
      final hasAdditional = schema.containsKey(
        VrAssistantConstants.keySchemaAdditionalProperties,
      );
      final additional =
          schema[VrAssistantConstants.keySchemaAdditionalProperties];
      if (hasAdditional && additional is! bool && additional is! Map) {
        return false;
      }

      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String) return false;
        if (props != null && props.containsKey(key)) {
          final propSchema = props[key];
          final typedPropSchema = propSchema is Map
              ? _strictStringKeyedMap(propSchema)
              : null;
          if (typedPropSchema == null ||
              !_matchesSchema(entry.value, typedPropSchema, depth: depth + 1)) {
            return false;
          }
        } else {
          if (additional == false) {
            return false;
          }
          if (additional is Map) {
            final typedAdditional = _strictStringKeyedMap(additional);
            if (typedAdditional == null ||
                !_matchesSchema(
                  entry.value,
                  typedAdditional,
                  depth: depth + 1,
                )) {
              return false;
            }
          }
        }
      }
    }

    return true;
  }

  static bool _matchesSingleType(Object? value, String expectedType) {
    return switch (expectedType) {
      VrAssistantConstants.keySchemaTypeObject => value is Map,
      VrAssistantConstants.keySchemaTypeString => value is String,
      VrAssistantConstants.keySchemaTypeInteger => value is int,
      VrAssistantConstants.keySchemaTypeNumber =>
        value is int || (value is double && value.isFinite),
      VrAssistantConstants.keySchemaTypeBoolean => value is bool,
      VrAssistantConstants.keySchemaTypeArray => value is List,
      VrAssistantConstants.keySchemaTypeNull => value == null,
      _ => false,
    };
  }

  static Map<String, Object?>? _strictStringKeyedMap(
    Map<Object?, Object?> raw,
  ) {
    final result = <String, Object?>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      if (key is! String) return null;
      result[key] = entry.value;
    }
    return result;
  }

  static bool _isSupportedJsonValue(Object? value) {
    if (value == null ||
        value is bool ||
        value is int ||
        value is String ||
        value is List ||
        value is Map) {
      return true;
    }
    if (value is double) return value.isFinite;
    return false;
  }

  /// Structural JSON equality per JSON Schema 2020-12 §4.2.2 / §6.1.2, bounded
  /// by [VrAssistantConstants.maxContextDepth].
  static bool _jsonValuesEqual(Object? a, Object? b, {required int depth}) {
    if (depth > VrAssistantConstants.maxContextDepth) return false;
    if (a == null || b == null) return a == null && b == null;
    if (a is bool || b is bool) return a is bool && b is bool && a == b;
    if (a is num || b is num) {
      if (a is! num || b is! num) return false;
      if (a is double && !a.isFinite) return false;
      if (b is double && !b.isFinite) return false;
      return a == b;
    }
    if (a is String || b is String) {
      if (a is! String || b is! String) return false;
      return _unicodeScalarLength(a) != null &&
          _unicodeScalarLength(b) != null &&
          a == b;
    }
    if (a is List || b is List) {
      if (a is! List || b is! List || a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_jsonValuesEqual(a[i], b[i], depth: depth + 1)) return false;
      }
      return true;
    }
    if (a is Map || b is Map) {
      if (a is! Map || b is! Map || a.length != b.length) return false;
      for (final key in b.keys) {
        if (key is! String) return false;
      }
      for (final entry in a.entries) {
        final key = entry.key;
        if (key is! String || !b.containsKey(key)) return false;
        if (!_jsonValuesEqual(entry.value, b[key], depth: depth + 1)) {
          return false;
        }
      }
      return true;
    }
    return false;
  }

  /// Counts Unicode scalar values (RFC 8259 / JSON Schema 2020-12 §6.3.1-6.3.2
  /// characters), returning `null` if [input] contains an ill-formed unpaired
  /// UTF-16 surrogate.
  static int? _unicodeScalarLength(String input) {
    var count = 0;
    final length = input.length;
    for (var i = 0; i < length; i++) {
      final unit = input.codeUnitAt(i);
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (i + 1 >= length) return null;
        final low = input.codeUnitAt(i + 1);
        if (low < 0xDC00 || low > 0xDFFF) return null;
        i++;
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return null;
      }
      count++;
    }
    return count;
  }
}
