import 'dart:async';

import '../../utils/constants/vr_assistant_constants.dart';
import '../../utils/constants/vr_assistant_translation_constants.dart';
import 'vr_assistant_context.dart';

/// Callback executed when a validated spatial tool action is invoked.
typedef VrAssistantToolHandler =
    FutureOr<Object?> Function(Map<String, Object?> arguments);

/// Schema and optional execution handler for a spatial action/tool exposed to
/// `neomage` or a universal AI provider.
class VrAssistantToolDefinition {
  VrAssistantToolDefinition({
    required this.name,
    required this.description,
    Map<String, Object?> parameterSchema = const <String, Object?>{
      VrAssistantConstants.keySchemaType:
          VrAssistantConstants.keySchemaTypeObject,
      VrAssistantConstants.keySchemaProperties: <String, Object?>{},
    },
    this.handler,
  }) : parameterSchema = VrAssistantContext.snapshotMap(parameterSchema) {
    if (name.trim().isEmpty) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorToolNameEmpty,
      );
    }
    validateParameterSchema(this.parameterSchema);
  }

  /// Validates that [schema] recursively uses only the closed, enforced JSON
  /// Schema subset defined in [VrAssistantConstants.supportedSchemaKeywords].
  ///
  /// Throws [ArgumentError] fail-closed whenever an unsupported keyword (such
  /// as `pattern`, `oneOf`, or `$ref`) or malformed constraint is encountered.
  static void validateParameterSchema(
    Map<Object?, Object?> schema, {
    int depth = 0,
  }) {
    if (depth > VrAssistantConstants.maxContextDepth) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorContextLimits,
      );
    }

    for (final entry in schema.entries) {
      final key = entry.key;
      if (key is! String ||
          !VrAssistantConstants.supportedSchemaKeywords.contains(key)) {
        throw ArgumentError(
          '${VrAssistantTranslationConstants.argErrorUnsupportedToolSchema} '
          '(keyword: $key)',
        );
      }
    }

    if (schema.containsKey(VrAssistantConstants.keyTitle) &&
        schema[VrAssistantConstants.keyTitle] is! String) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }
    if (schema.containsKey(VrAssistantConstants.keyDescription) &&
        schema[VrAssistantConstants.keyDescription] is! String) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaType)) {
      final rawType = schema[VrAssistantConstants.keySchemaType];
      if (rawType is String) {
        if (!VrAssistantConstants.supportedSchemaTypes.contains(rawType)) {
          throw ArgumentError(
            VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
          );
        }
      } else if (rawType is List && rawType.isNotEmpty) {
        for (final item in rawType) {
          if (item is! String ||
              !VrAssistantConstants.supportedSchemaTypes.contains(item)) {
            throw ArgumentError(
              VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
            );
          }
        }
      } else {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaEnum)) {
      final enumValues = schema[VrAssistantConstants.keySchemaEnum];
      if (enumValues is! List || enumValues.isEmpty) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
      for (final candidate in enumValues) {
        _validateEnumJsonValue(candidate, depth: depth + 1);
      }
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaRequired)) {
      final requiredKeys = schema[VrAssistantConstants.keySchemaRequired];
      if (requiredKeys is! List ||
          requiredKeys.any((k) => k is! String || k.isEmpty)) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaProperties)) {
      final rawProps = schema[VrAssistantConstants.keySchemaProperties];
      if (rawProps is! Map) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
      for (final prop in rawProps.entries) {
        if (prop.key is! String ||
            (prop.key as String).isEmpty ||
            prop.value is! Map) {
          throw ArgumentError(
            VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
          );
        }
        validateParameterSchema(
          prop.value as Map<Object?, Object?>,
          depth: depth + 1,
        );
      }
    }

    if (schema.containsKey(
      VrAssistantConstants.keySchemaAdditionalProperties,
    )) {
      final additional =
          schema[VrAssistantConstants.keySchemaAdditionalProperties];
      if (additional is Map) {
        validateParameterSchema(additional, depth: depth + 1);
      } else if (additional is! bool) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
    }

    if (schema.containsKey(VrAssistantConstants.keySchemaItems)) {
      final items = schema[VrAssistantConstants.keySchemaItems];
      if (items is! Map) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
      validateParameterSchema(items, depth: depth + 1);
    }

    final minLen = _validateNonNegativeIntBound(
      schema,
      VrAssistantConstants.keySchemaMinLength,
    );
    final maxLen = _validateNonNegativeIntBound(
      schema,
      VrAssistantConstants.keySchemaMaxLength,
    );
    if (minLen != null && maxLen != null && minLen > maxLen) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }

    final minItems = _validateNonNegativeIntBound(
      schema,
      VrAssistantConstants.keySchemaMinItems,
    );
    final maxItems = _validateNonNegativeIntBound(
      schema,
      VrAssistantConstants.keySchemaMaxItems,
    );
    if (minItems != null && maxItems != null && minItems > maxItems) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }

    final minVal = _validateFiniteNumBound(
      schema,
      VrAssistantConstants.keySchemaMinimum,
    );
    final maxVal = _validateFiniteNumBound(
      schema,
      VrAssistantConstants.keySchemaMaximum,
    );
    if (minVal != null && maxVal != null && minVal > maxVal) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }
  }

  static int? _validateNonNegativeIntBound(
    Map<Object?, Object?> schema,
    String key,
  ) {
    if (!schema.containsKey(key)) return null;
    final raw = schema[key];
    if (raw is! int || raw < 0) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }
    return raw;
  }

  static num? _validateFiniteNumBound(
    Map<Object?, Object?> schema,
    String key,
  ) {
    if (!schema.containsKey(key)) return null;
    final raw = schema[key];
    if (raw is! num || (raw is double && !raw.isFinite)) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
      );
    }
    return raw;
  }

  static void _validateEnumJsonValue(Object? value, {required int depth}) {
    if (depth > VrAssistantConstants.maxContextDepth) {
      throw ArgumentError(
        VrAssistantTranslationConstants.argErrorContextLimits,
      );
    }
    if (value == null || value is bool || value is String) {
      return;
    }
    if (value is num) {
      if (value is double && !value.isFinite) {
        throw ArgumentError(
          VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
        );
      }
      return;
    }
    if (value is List) {
      for (final item in value) {
        _validateEnumJsonValue(item, depth: depth + 1);
      }
      return;
    }
    if (value is Map) {
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw ArgumentError(
            VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
          );
        }
        _validateEnumJsonValue(entry.value, depth: depth + 1);
      }
      return;
    }
    throw ArgumentError(
      VrAssistantTranslationConstants.argErrorUnsupportedToolSchema,
    );
  }

  final String name;
  final String description;
  final Map<String, Object?> parameterSchema;
  final VrAssistantToolHandler? handler;

  /// Converts this tool definition to `neomage` / Anthropic `ToolDefinition` map format.
  Map<String, Object?> toNeomageToolMap() => <String, Object?>{
    VrAssistantConstants.keyName: name,
    VrAssistantConstants.keyDescription: description,
    VrAssistantConstants.keyInputSchema: parameterSchema,
  };

  /// Converts this tool definition to OpenAI `tools` function schema format.
  Map<String, Object?> toOpenAiToolMap() => <String, Object?>{
    VrAssistantConstants.keyType: VrAssistantConstants.keyTypeFunction,
    VrAssistantConstants.keyFunction: <String, Object?>{
      VrAssistantConstants.keyName: name,
      VrAssistantConstants.keyDescription: description,
      VrAssistantConstants.keyParameters: parameterSchema,
    },
  };

  /// Converts this tool definition to Gemini `functionDeclarations` item format.
  Map<String, Object?> toGeminiFunctionDeclaration() => <String, Object?>{
    VrAssistantConstants.keyName: name,
    VrAssistantConstants.keyDescription: description,
    VrAssistantConstants.keyParameters: parameterSchema,
  };
}
