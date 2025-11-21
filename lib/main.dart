
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const WeatherDashboardApp());
}

class WeatherDashboardApp extends StatelessWidget {
  const WeatherDashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Personalized Weather Dashboard',
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: Colors.blueGrey,
        scaffoldBackgroundColor: const Color(0xFF1a202c),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Colors.white),
          bodyLarge: TextStyle(color: Colors.white),
          titleLarge: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.blueGrey.withOpacity(0.2),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blueGrey.shade700,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      home: const WeatherHomePage(),
    );
  }
}

class WeatherHomePage extends StatefulWidget {
  const WeatherHomePage({super.key});

  @override
  State<WeatherHomePage> createState() => _WeatherHomePageState();
}

class _WeatherHomePageState extends State<WeatherHomePage> {
  final TextEditingController _indexController =
  TextEditingController(text: '224148M'); // pre-filled allowed
  bool _isLoading = false;
  String? _error;
  double? _lat;
  double? _lon;
  Map<String, dynamic>? _weather; // parsed current_weather JSON map
  String? _requestUrl;
  String? _lastUpdatedDevice;
  bool _isCached = false;

  static const String cacheKey = 'last_successful_weather';

  @override
  void initState() {
    super.initState();
    _loadCached();
  }

  void _computeCoordsFromIndex(String index) {
    // Expect index length >=4 and starts with digits
    setState(() {
      _error = null;
      _isCached = false;
      _weather = null;
      _requestUrl = null;
      _lastUpdatedDevice = null;
    });

    try {
      if (index.length < 4) throw Exception('Index must have at least 4 characters');

      final firstTwo = int.parse(index.substring(0, 2));
      final nextTwo = int.parse(index.substring(2, 4));

      final lat = 5 + (firstTwo / 10.0);
      final lon = 79 + (nextTwo / 10.0);

      setState(() {
        _lat = double.parse(lat.toStringAsFixed(2));
        _lon = double.parse(lon.toStringAsFixed(2));
      });
    } catch (e) {
      setState(() {
        _error = 'Invalid index format. Make sure first 4 chars are digits.';
        _lat = null;
        _lon = null;
      });
    }
  }

  String _buildRequestUrl(double lat, double lon) {
    return 'https://api.open-meteo.com/v1/forecast'
        '?latitude=${lat.toString()}&longitude=${lon.toString()}&current_weather=true';
  }

  Future<void> _fetchWeather() async {
    final idx = _indexController.text.trim();
    if (idx.isEmpty) {
      setState(() {
        _error = 'Student Index cannot be empty.';
      });
      return;
    }
    _computeCoordsFromIndex(idx);

    if (_lat == null || _lon == null) return;

    final url = _buildRequestUrl(_lat!, _lon!);

    setState(() {
      _isLoading = true;
      _error = null;
      _isCached = false;
      _requestUrl = url;
    });

    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw Exception('Server returned ${response.statusCode}');
      }
      final Map<String, dynamic> data = json.decode(response.body);
      if (data.containsKey('current_weather') && data['current_weather'] is Map) {
        final cw = Map<String, dynamic>.from(data['current_weather']);
        setState(() {
          _weather = cw;
          _lastUpdatedDevice = DateTime.now().toLocal().toString();
          _isCached = false;
        });
        // Save to cache
        final prefs = await SharedPreferences.getInstance();
        final cacheObj = json.encode({
          'index': idx,
          'lat': _lat,
          'lon': _lon,
          'request_url': url,
          'timestamp_device': _lastUpdatedDevice,
          'data': cw,
        });
        await prefs.setString(cacheKey, cacheObj);
      } else {
        throw Exception('Unexpected API response');
      }
    } catch (e) {
      // Try to load cache
      await _loadCached(onlyIfMatchesIndex: idx);
      setState(() {
        _error = 'Failed to fetch live data: ${e.toString()}. Showing cached if available.';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadCached({String? onlyIfMatchesIndex}) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(cacheKey);
    if (cached == null) return;
    try {
      final Map<String, dynamic> c = json.decode(cached);
      if (onlyIfMatchesIndex != null && c['index'] != onlyIfMatchesIndex) return;
      setState(() {
        if(onlyIfMatchesIndex != null) _indexController.text = onlyIfMatchesIndex;
        _lat = (c['lat'] as num).toDouble();
        _lon = (c['lon'] as num).toDouble();
        _weather = Map<String, dynamic>.from(c['data']);
        _requestUrl = c['request_url']?.toString();
        _lastUpdatedDevice = c['timestamp_device']?.toString();
        _isCached = true;
      });
    } catch (_) {
      // ignore parse errors
    }
  }

  IconData _getWeatherIcon(num? code) {
    if (code == null) return Icons.help_outline;
    switch (code) {
      case 0:
        return Icons.wb_sunny_outlined;
      case 1:
      case 2:
      case 3:
        return Icons.cloud_outlined;
      case 45:
      case 48:
        return Icons.filter_drama_outlined;
      case 51:
      case 53:
      case 55:
        return Icons.grain_outlined;
      case 61:
      case 63:
      case 65:
        return Icons.water_drop_outlined;
      case 80:
      case 81:
      case 82:
        return Icons.shower_outlined;
      case 95:
        return Icons.flash_on_outlined;
      case 96:
      case 99:
        return Icons.thunderstorm_outlined;
      case 71:
      case 73:
      case 75:
      case 77:
      case 85:
      case 86:
        return Icons.ac_unit_outlined;
      default:
        return Icons.help_outline;
    }
  }

  String _getWeatherDescription(num? code) {
    if (code == null) return 'Unknown';
    // Simplified descriptions
    switch (code) {
      case 0: return 'Clear Sky';
      case 1: return 'Mainly Clear';
      case 2: return 'Partly Cloudy';
      case 3: return 'Overcast';
      case 45: case 48: return 'Fog';
      case 51: case 53: case 55: return 'Drizzle';
      case 61: case 63: case 65: return 'Rain';
      case 66: case 67: return 'Freezing Rain';
      case 71: case 73: case 75: case 77: return 'Snow';
      case 80: case 81: case 82: return 'Rain Showers';
      case 85: case 86: return 'Snow Showers';
      case 95: case 96: case 99: return 'Thunderstorm';
      default: return 'Unknown';
    }
  }

  @override
  Widget build(BuildContext context) {
    final temp = _weather?['temperature'];
    final wind = _weather?['windspeed'];
    final code = _weather?['weathercode'];

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('Weather Dashboard', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 20),
              TextField(
                controller: _indexController,
                decoration: const InputDecoration(
                  labelText: 'Student Index (e.g., 194174B)',
                ),
                onSubmitted: (_) => _fetchWeather(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _fetchWeather,
                  icon: _isLoading ? const SizedBox.shrink() : const Icon(Icons.cloud_download_outlined),
                  label: _isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Fetch Weather'),
                ),
              ),
              const SizedBox(height: 20),
              if (_error != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                ),
              if (_weather != null)
                _buildWeatherDisplay(temp, wind, code),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeatherDisplay(dynamic temp, dynamic wind, dynamic code) {
    return Column(
      children: [
        if (_isCached)
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              'Displaying cached data',
              style: TextStyle(color: Colors.yellow.shade700, fontStyle: FontStyle.italic),
            ),
          ),
        Text(
          'Lat: ${_lat?.toStringAsFixed(2)}, Lon: ${_lon?.toStringAsFixed(2)}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 16),
        Icon(_getWeatherIcon(code), size: 80, color: Colors.yellow.shade600),
        const SizedBox(height: 8),
        Text(
          '${temp?.toString() ?? '—'}°C',
          style: Theme.of(context).textTheme.displayLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        Text(
          _getWeatherDescription(code),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white.withOpacity(0.8)),
        ),
        const SizedBox(height: 24),
        const Divider(color: Colors.white24),
        const SizedBox(height: 12),
        Wrap(
          spacing: 30,
          runSpacing: 20,
          alignment: WrapAlignment.center,
          children: [
            _buildDetailItem(Icons.air_outlined, 'Wind', '${wind?.toString() ?? '—'} km/h'),
            _buildDetailItem(Icons.thermostat_outlined, 'Feels Like', 'N/A'),
            _buildDetailItem(Icons.numbers_outlined, 'Weather Code', code?.toString() ?? '—'),
          ],
        ),
         if (_lastUpdatedDevice != null) ...[
          const SizedBox(height: 24),
          Text(
            'Last updated: $_lastUpdatedDevice',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white54, fontSize: 10),
            textAlign: TextAlign.center,
          ),
        ]
      ],
    );
  }

  Widget _buildDetailItem(IconData icon, String label, String value) {
    return SizedBox(
      width: 100,
      child: Column(
        children: [
          Icon(icon, color: Colors.blueGrey.shade200, size: 28),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
