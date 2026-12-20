import 'dart:async';

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/providers/map.dart';
import 'package:campus_mobile_experimental/ui/common/build_info.dart';
import 'package:campus_mobile_experimental/ui/profile/login.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:app_links/app_links.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/utils/webview.dart';

class Profile extends StatelessWidget {
  /// deep links are received by this method
  /// the specific host needs to be added in AndroidManifest.xml and Info.plist
  /// currently, this method handles executing custom map query
  Future<Null> initUniLinks(BuildContext context) async {
    final appLinks = AppLinks();
    StreamSubscription? _sub;

    Uri? initialUri = await appLinks.getInitialAppLink();
    String? initialLink = initialUri?.toString();
    final bool hasInitialLink = initialLink != null;
    final bool isSearchMapLink = hasInitialLink && initialLink.contains("deeplinking.searchmap");
    if (hasInitialLink && isSearchMapLink) {
      var uri = Uri.dataFromString(initialLink);
      var query = uri.queryParameters['query']!;
      Provider.of<MapsDataProvider>(context, listen: false).searchBarController.text = query;
      Provider.of<MapsDataProvider>(context, listen: false).fetchLocations();
      Provider.of<BottomNavigationBarProvider>(context, listen: false).currentIndex = NavigatorConstants.MAP_TAB;
    }

    _sub = appLinks.uriLinkStream.listen((Uri? uri) async {
      String? link = uri?.toString();
      final bool hasLink = link != null;
      final bool isSearchMapLink = hasLink && link.contains("deeplinking.searchmap");
      if (hasLink && isSearchMapLink) {
        var query = uri!.queryParameters['query']!;
        Provider.of<MapsDataProvider>(context, listen: false).searchBarController.text = query;
        Provider.of<MapsDataProvider>(context, listen: false).fetchLocations();
        Provider.of<BottomNavigationBarProvider>(context, listen: false).currentIndex = NavigatorConstants.MAP_TAB;
        _sub?.cancel();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final _userDataProvider = Provider.of<UserDataProvider>(context);
    final isLoggedIn = _userDataProvider.isLoggedIn;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final linkStyle = (isDark ? linkTextDark : linkTextLight).copyWith(fontSize: 20);

    initUniLinks(context);
    return Material(
      color: isDark ? darkPrimaryColor : lightAccentColor,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                Login(),
                Divider(
                  color: isDark ? listTileDividerColorDark : listTileDividerColorLight,
                  height: 1,
                  thickness: 0.5,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    'SETTINGS & SUPPORT',
                    style: (isDark ? titleMediumDark : titleMediumLight).copyWith(fontSize: 20),
                  ),
                ),
                ListTileTheme(
                  data: Theme.of(context).listTileTheme.copyWith(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    minLeadingWidth: 24,
                    horizontalTitleGap: 24,
                    minVerticalPadding: 8,
                    minTileHeight: 48,
                    titleTextStyle: linkStyle,
                  ),
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(Icons.drag_handle, color: Theme.of(context).iconTheme.color, size: 24),
                        title: const Text('Card Settings'),
                        onTap: () {
                          Navigator.pushNamed(context, RoutePaths.CARDS_VIEW);
                        },
                      ),
                      ListTile(
                        leading: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: isDark ? darkLogoBorderColor : lightPrimaryColor, width: 2),
                          ),
                          child: Icon(Icons.question_mark, color: Theme.of(context).iconTheme.color, size: 18),
                        ),
                        title: const Text('Feedback & Support'),
                        onTap: handleFeedbackTap,
                      ),
                      ListTile(
                        leading: Icon(Icons.lock, color: Theme.of(context).iconTheme.color, size: 24),
                        title: const Text('View Privacy Policy'),
                        onTap: handlePrivacyTap,
                      ),
                      ListTile(
                        leading: Icon(Icons.star, color: Theme.of(context).iconTheme.color, size: 24),
                        title: const Text('Triton Credits'),
                        onTap: () => Navigator.pushNamed(context, RoutePaths.TRITON_CREDITS),
                      ),
                      if (isLoggedIn)
                        ListTile(
                          leading: Icon(
                            Icons.warning_amber_rounded,
                            color: Theme.of(context).iconTheme.color,
                            size: 24,
                          ),
                          title: const Text('Report a Campus Facility Issue'),
                          onTap: handleReportTap,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          BuildInfo(), // This will be at the bottom
        ],
      ),
    );
  }

  // handleNotificationsTap(BuildContext context) {
  //   Navigator.pushNamed(context, RoutePaths.NOTIFICATIONSFilter);
  // }

  Future<void> handleFeedbackTap() async {
    openLink(SupportConstants.FEEDBACK_URL);
  }

  Future<void> handlePrivacyTap() async {
    const privacyUrl = "https://mobile.ucsd.edu/privacy-policy.html";
    openLink(privacyUrl);
  }

  Future<void> handleReportTap() async {
    const reportUrl = "https://experience.arcgis.com/experience/91b8f66d6fa547f481c2a1cb6af252d0";
    openLink(reportUrl);
  }
}
