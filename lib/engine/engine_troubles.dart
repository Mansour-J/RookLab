import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/engine/tablebases.dart';

/// Something that the user has chosen for the engine, and that does not work. The app goes on without it.
enum EngineTrouble { memory, tablebases, ownEngine }

/// What does not work at the moment. The user is told when something is added.
final engineTroublesProvider = NotifierProvider<EngineTroubles, Set<EngineTrouble>>(
  EngineTroubles.new,
);

class EngineTroubles extends Notifier<Set<EngineTrouble>> {
  @override
  Set<EngineTrouble> build() {
    // Whatever is chosen next gets its own chance.
    ref
      ..listen(engineMemoryProvider, (_, _) => remove(EngineTrouble.memory))
      ..listen(tablebaseFolderProvider, (_, _) => remove(EngineTrouble.tablebases))
      ..listen(ownEngineProvider, (_, _) => remove(EngineTrouble.ownEngine));
    return const {};
  }

  bool has(EngineTrouble trouble) => state.contains(trouble);

  void add(EngineTrouble trouble) {
    if (!state.contains(trouble)) state = {...state, trouble};
  }

  void remove(EngineTrouble trouble) {
    if (state.contains(trouble)) state = {...state}..remove(trouble);
  }
}
