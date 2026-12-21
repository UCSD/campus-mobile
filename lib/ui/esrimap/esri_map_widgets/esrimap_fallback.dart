import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:flutter/material.dart';

/// Keeps location search usable after the native screen has been released.
class EsriMapFallback extends StatefulWidget {
  const EsriMapFallback({
    super.key,
    required this.message,
    required this.search,
    required this.openExternal,
    required this.onRetry,
    required this.isRetryPending,
    this.initialQuery = '',
    this.initialResults = const [],
    this.onQueryChanged,
    this.onResultsChanged,
  });

  final String message;
  final Future<List<MapSearchResult>> Function(String query) search;
  final Future<bool> Function(MapSearchResult result) openExternal;
  final VoidCallback onRetry;
  final bool isRetryPending;
  final String initialQuery;
  final List<MapSearchResult> initialResults;
  final ValueChanged<String>? onQueryChanged;
  final ValueChanged<List<MapSearchResult>>? onResultsChanged;

  @override
  State<EsriMapFallback> createState() => _EsriMapFallbackState();
}

class _EsriMapFallbackState extends State<EsriMapFallback> {
  late final _query = TextEditingController(text: widget.initialQuery);
  late List<MapSearchResult> _results = widget.initialResults.toList();
  bool _loading = false;
  int _request = 0;
  String? _feedback;

  Future<void> _search() async {
    final query = _query.text.trim();
    if (_loading || query.isEmpty) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _feedback = null;
    });
    try {
      final results = await widget.search(query);
      if (!mounted || request != _request) return;
      setState(() => _results = results);
      widget.onResultsChanged?.call(results);
    } catch (_) {
      if (mounted && request == _request) setState(() => _feedback = 'Search could not load. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(MapSearchResult result) async {
    var opened = false;
    try {
      opened = await widget.openExternal(result);
    } catch (_) {}
    if (mounted && !opened) setState(() => _feedback = 'Could not open a maps app for this location.');
  }

  @override
  void dispose() {
    _request++;
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Semantics(liveRegion: true, child: Text(widget.message)),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: widget.isRetryPending ? null : widget.onRetry,
                  child: const Text('Reload map'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  onChanged: (query) {
                    _request++;
                    widget.onQueryChanged?.call(query);
                  },
                  decoration: InputDecoration(
                    labelText: 'Search campus locations',
                    suffixIcon: IconButton(tooltip: 'Search', onPressed: _search, icon: const Icon(Icons.search)),
                  ),
                ),
                if (_loading) const LinearProgressIndicator(),
                if (_feedback != null) Semantics(liveRegion: true, child: Text(_feedback!)),
              ],
            ),
          ),
          Expanded(
            child: _results.isEmpty
                ? const Center(child: Text('Search for a location to open in a maps app.'))
                : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (_, index) {
                      final result = _results[index];
                      return ListTile(
                        title: Text(result.name),
                        subtitle: result.subtitle.isEmpty ? null : Text(result.subtitle),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () => _open(result),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}
