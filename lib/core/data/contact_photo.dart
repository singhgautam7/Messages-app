import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channel/api.g.dart';
import '../settings/settings_store.dart';
import 'apis.dart';

/// The picture for an avatar of [size], or null when there is none or the user turned them off.
ContactPhoto? contactPhoto(WidgetRef ref, String? uri, double size) => uri == null || ref.watch(settingProvider('ui.contactPhotos')) != true
    ? null
    : ContactPhoto(ref.watch(threadApiProvider), uri, px: (size * 3).round());

/// A contact's picture. Android keeps it behind a `content://` address that only the engine can read.
@immutable
class ContactPhoto extends ImageProvider<ContactPhoto> {
  const ContactPhoto(this.api, this.uri, {required this.px});
  final ThreadApi api;
  final String uri;

  /// Width to decode to.
  final int px;

  /// Android's own thumbnails are 96 px wide.
  bool get _large => px > 160;

  @override
  Future<ContactPhoto> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ContactPhoto key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load(decode));

  Future<ImageInfo> _load(ImageDecoderCallback decode) async {
    final bytes = await api.contactPhoto(uri, _large);
    if (bytes == null || bytes.isEmpty) {
      // Asked again next time: the phone book may be back.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      throw StateError('no contact photo');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await decode(buffer, getTargetSize: (w, h) => w <= px ? ui.TargetImageSize(width: w, height: h) : ui.TargetImageSize(width: px));
    final frame = await codec.getNextFrame();
    codec.dispose();
    return ImageInfo(image: frame.image);
  }

  @override
  bool operator ==(Object other) => other is ContactPhoto && other.uri == uri && other.px == px;

  @override
  int get hashCode => Object.hash(uri, px);

  @override
  String toString() => 'ContactPhoto';
}
