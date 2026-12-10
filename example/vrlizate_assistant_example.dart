import 'package:vrlizate_assistant/vrlizate_assistant.dart';

/// Minimal example creating an immutable spatial assistant request.
VrAssistantRequest buildSampleRequest() {
  final context = VrAssistantContext(
    experienceId: 'nexus_observatory',
    title: 'Nexus VRlizate',
    details: const {'room': 'observatory'},
    allowedActions: const {'recenter'},
  );
  return VrAssistantRequest(
    text: 'Recenter my view in the observatory.',
    context: context,
  );
}

void main() {
  final request = buildSampleRequest();
  assert(!request.hasImage && request.context.experienceId == 'nexus_observatory');
}
