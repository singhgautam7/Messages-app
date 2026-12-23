import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channel/api.g.dart';

/// The host APIs as providers, so tests can override them.
final settingsApiProvider = Provider<SettingsApi>((ref) => SettingsApi());
