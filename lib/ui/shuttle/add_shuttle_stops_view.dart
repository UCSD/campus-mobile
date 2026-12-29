import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:campus_mobile_experimental/ui/common/app_snack_bar.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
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
        Scaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(50),
            child: CMAppBar(title: RouteTitles.TITLE_MAP[RoutePaths.ADD_SHUTTLE_STOPS_VIEW]),
          ),
          body: buildAllLocationsList(context),
        ),
        if (isAddingStop) ...[
          ModalBarrier(dismissible: false, color: darkPrimaryBgColor.withValues(alpha: 0.35)),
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: TextField(
            style: theme.textTheme.bodyMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w500, color: textColor),
            cursorColor: focusColor,
            onChanged: (text) => setState(() => _searchQuery = text),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              prefixIcon: Icon(Icons.search, color: hintColor, size: 22),
              hintText: 'Search stops',
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: hintColor,
              ),
              filled: true,
              fillColor: isDark ? darkPrimaryColor : lightTextColor,
              border: border,
              enabledBorder: border.copyWith(borderSide: BorderSide(color: hintColor.withValues(alpha: 0.8))),
              focusedBorder: border.copyWith(borderSide: BorderSide(color: focusColor, width: 2)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Text(
            'Click on a stop to add it to your list',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 14),
          ),
        ),
        Expanded(child: CustomScrollView(slivers: createSections(context))),
      ],
    );
  }

  List<Widget> createSections(BuildContext context) {
    List<Widget> sections = [];
    final dividerColor = Theme.of(context).brightness == Brightness.dark
        ? darkPrimaryColor2.withValues(alpha: 0.12)
        : lightPrimaryColor.withValues(alpha: 0.10);

    _shuttleDataProvider.stopsNotSelectedByDistrict(query: _searchQuery).forEach((district, stops) {
      sections.add(
        SliverStickyHeader(
          header: buildDistrictHeader(context, district),
          sliver: SliverList.separated(
            itemBuilder: (context, index) => buildStopTile(stops[index]),
            separatorBuilder: (context, index) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, thickness: 1, color: dividerColor),
            ),
            itemCount: stops.length,
          ),
        ),
      );
    });

    if (sections.isEmpty && _searchQuery.trim().isNotEmpty) {
      sections.add(const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No stops found.'))));
    }

    return sections;
  }

  Widget buildDistrictHeader(BuildContext context, String district) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? linkTextColorDark : linkTextColorLight;
    final textColor = isDark ? darkPrimaryColor2 : lightPrimaryColor;
    final dividerColor = isDark ? darkPrimaryColor2.withValues(alpha: 0.12) : lightPrimaryColor.withValues(alpha: 0.10);

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: Color.alphaBlend(accentColor.withValues(alpha: 0.07), theme.scaffoldBackgroundColor),
        border: Border(bottom: BorderSide(color: dividerColor)),
      ),
      child: Text(
        district == 'Other' ? 'Off-Campus' : district,
        style: theme.textTheme.labelLarge?.copyWith(fontSize: 14, color: textColor),
      ),
    );
  }

  Widget buildStopTile(ShuttleStopModel model) => ListTile(
    key: Key(model.id.toString()),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    minTileHeight: 56,
    minVerticalPadding: 12,
    title: Text(
      model.name,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: Theme.of(context).brightness == Brightness.dark ? darkPrimaryColor2 : lightPrimaryColor,
      ),
    ),
    trailing: Icon(
      Icons.add_circle_outline,
      size: 22,
      color: Theme.of(context).brightness == Brightness.dark ? linkTextColorDark : linkTextColorLight,
    ),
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
