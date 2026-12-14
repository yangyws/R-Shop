import '../../../models/config/provider_config.dart';
import '../../../models/game_item.dart';

class LibraryEntry {
  final String filename;
  final String displayName;
  final String cardTitle;
  final String url;
  final String? coverUrl;
  final String systemSlug;
  final ProviderConfig? providerConfig;
  final bool hasThumbnail;

  const LibraryEntry({
    required this.filename,
    required this.displayName,
    required this.cardTitle,
    required this.url,
    this.coverUrl,
    required this.systemSlug,
    this.providerConfig,
    this.hasThumbnail = false,
  });

  /// True when this RomM item is a cloud-only Minerva BT entry (`missing_from_fs`).
  bool get isMinervaCloud => url.endsWith(GameItem.minervaBtFragment);

  /// True when this entry is directly downloadable from RomM/SMB/FTP/Web.
  bool get isDirectRemote => !isMinervaCloud && providerConfig != null;
}
