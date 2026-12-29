import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/ui/common/content_status.dart';
import 'package:campus_mobile_experimental/ui/events/event_tile.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class EventsAll extends StatelessWidget {
  const EventsAll({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<EventsDataProvider>(context);
    if (provider.isLoading && !provider.hasData)
      return Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.secondary));
    if (provider.eventsModels.isEmpty) {
      final failed = provider.error != null && provider.error != 'No events found.';
      return Center(
        child: ContentStatus(
          message: failed ? 'Unable to load events. Please try again.' : 'No events found.',
          onRetry: failed ? () => provider.fetchEvents() : null,
        ),
      );
    }
    return Padding(padding: const EdgeInsets.only(top: 16.0), child: buildEventsList(provider.eventsModels, context));
  }

  Widget buildEventsList(List<EventModel> listOfEvents, BuildContext context) {
    final List<Widget> eventTiles = [];

    for (var i = 0; i < listOfEvents.length; i++) {
      final EventModel item = listOfEvents[i];
      final tile = EventTile(data: item);
      eventTiles.add(tile);
    }

    if (listOfEvents.length > 0) {
      return GridView.count(
        crossAxisCount: 2,
        crossAxisSpacing: 1,
        mainAxisSpacing: 8,
        mainAxisExtent: 300,
        children: eventTiles,
      );
    } else {
      return const Center(child: ContentStatus(message: 'No events found.'));
    }
  }
}
