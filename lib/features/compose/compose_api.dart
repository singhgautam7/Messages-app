import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/compose.g.dart';

final composeApiProvider = Provider<ComposeApi>((ref) => ComposeApi());
