import 'api_service.dart';

class MapTileSource {
  MapTileSource({
    required bool isWeb,
    String apiBaseUrl = ApiService.defaultBaseUrl,
    String configuredUrl = const String.fromEnvironment('MAP_TILE_URL'),
  }) : urlTemplate = configuredUrl.isNotEmpty
           ? configuredUrl
           : _defaultUrl(apiBaseUrl),
       headers = isWeb
           ? const {}
           : const {
               'User-Agent': 'ThoXay (vn.thoxay.tho_xay_mobile; https://thoxay.vercel.app)',
             };
  final String urlTemplate;
  final Map<String, String> headers;
  static String _defaultUrl(String apiBaseUrl) {
    final origin = Uri.parse(apiBaseUrl);
    if (origin.scheme == 'http' ||
        origin.host == 'localhost' ||
        origin.host == '127.0.0.1' ||
        origin.host.endsWith('.onrender.com')) {
      return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
    }
    return '${apiBaseUrl.replaceFirst(RegExp(r'/+$'), '')}/map-tiles/{z}/{x}/{y}.png';
  }
}
