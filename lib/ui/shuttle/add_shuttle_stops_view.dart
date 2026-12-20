import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:campus_mobile_experimental/ui/common/app_snack_bar.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:provider/provider.dart';

class AddShuttleStopsView extends StatefulWidget {
  @override
  _AddShuttleStopsViewState createState() => _AddShuttleStopsViewState();
}

class _AddShuttleStopsViewState extends State<AddShuttleStopsView> {
  /// STATES
  var isAddingStop = false;
  var _searchQuery = '';

  /// PROVIDERS
  late ShuttleDataProvider _shuttleDataProvider;

  @override
  Widget build(BuildContext context) {
    _shuttleDataProvider = Provider.of<ShuttleDataProvider>(context);

    return Stack(
      children: <Widget>[
        ContainerView(child: buildAllLocationsList(context)),
        if (isAddingStop) ...[
          const ModalBarrier(dismissible: false, color: Colors.black26),
          Center(
            child: SizedBox(
              height: 32,
              width: 32,
              child: CircularProgressIndicator(color: Theme.of(context).colorScheme.secondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget buildAllLocationsList(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? darkPrimaryColor2 : lightPrimaryColor;
    final hintColor = isDark ? descriptiveTextColorDark : descriptiveTextColorLight;
    final focusColor = isDark ? linkTextColorDark : linkTextColorLight;
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(8));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: TextField(
            style: theme.textTheme.titleMedium?.copyWith(color: textColor),
            cursorColor: focusColor,
            onChanged: (text) => setState(() => _searchQuery = text),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search, color: hintColor),
              hintText: 'Search stops',
              hintStyle: TextStyle(color: hintColor),
              filled: true,
              fillColor: isDark ? darkPrimaryColor : Colors.white,
              border: border,
              enabledBorder: border.copyWith(borderSide: BorderSide(color: hintColor)),
              focusedBorder: border.copyWith(borderSide: BorderSide(color: focusColor, width: 2)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(
            'Click on a stop to add it to your list',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Expanded(child: CustomScrollView(slivers: createSections(context))),
      ],
    );
  }

  List<Widget> createSections(BuildContext context) {
    List<Widget> sections = [];

    _shuttleDataProvider.stopsNotSelectedByDistrict(query: _searchQuery).forEach((district, stops) {
      sections.add(
        SliverStickyHeader(
          header: buildDistrictHeader(context, district),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => buildStopTile(stops[index]),
              childCount: stops.length,
            ),
          ),
        ),
      );
    });

    if (sections.isEmpty && _searchQuery.trim().isNotEmpty) {
      sections.add(const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No stops found.'))));
    }

    return sections;
  }

  Widget buildDistrictHeader(BuildContext context, String district) => Container(
    width: double.infinity,
    color: Theme.of(context).brightness == Brightness.light ? lightPrimaryColor : descriptiveTextColorLight,
    child: Padding(
      padding: const EdgeInsets.all(12.0),
      child: Text(district, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white)),
    ),
  );

  Widget buildStopTile(ShuttleStopModel model) => ListTile(
    key: Key(model.id.toString()),
    title: Text(model.name),
    onTap: () async {
      if (isAddingStop) return;
      if (_shuttleDataProvider.stopsToRender.length >= 5) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        showDialog(
          context: context,
          builder: (context) => AlertDialogWidget(
            type: MessageTypeConstants.ERROR,
            icon: Icons.block_flipped,
            title: LoginConstants.SHUTTLE_MAX_TITLE,
            description: LoginConstants.SHUTTLE_MAX_DESC,
            onClose: () => Navigator.of(context).pop(),
          ),
        );
        return;
      }
      setState(() {
        isAddingStop = true;
      });
      await _shuttleDataProvider.addStop(model.id);
      if (!mounted) return;
      setState(() => isAddingStop = false);
      AppSnackBar.show(context, 'Stop added!');
    },
  );
}
