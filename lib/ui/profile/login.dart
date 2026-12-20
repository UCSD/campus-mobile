import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/remembered_username.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class Login extends StatefulWidget {
  @override
  _LoginState createState() => _LoginState();
}

class _LoginState extends State<Login> {
  /// STATES
  var _passwordObscured = true;
  bool _rememberUsername = false;
  bool _rememberUsernameTouched = false;
  bool _emailFieldTouched = false;

  /// PROVIDERS
  late UserDataProvider _userDataProvider;

  /// SERVICES
  final _emailTextFieldController = TextEditingController();
  final _passwordTextFieldController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreRememberedUsername();
  }

  /// Prefills the last remembered email, without ever overwriting input the
  /// user already started typing while the preferences read resolved.
  Future<void> _restoreRememberedUsername() async {
    final remembered = await RememberedUsername.read();
    if (!mounted) return;
    setState(() {
      if (!_rememberUsernameTouched) _rememberUsername = remembered != null;
      if (remembered != null && !_emailFieldTouched && _emailTextFieldController.text.isEmpty) {
        _emailTextFieldController.value = TextEditingValue(
          text: remembered,
          selection: TextSelection.collapsed(offset: remembered.length),
        );
      }
    });
  }

  /// Unchecking forgets the email immediately, so "unchecked" always means
  /// nothing is stored rather than waiting for the next submit.
  Future<void> _setRememberUsername(bool value) async {
    _rememberUsernameTouched = true;
    setState(() => _rememberUsername = value);
    if (!value) await RememberedUsername.clear();
  }

  /// Runs on submit so a wrong password does not cost the user the email
  /// they just typed.
  Future<void> _persistRememberedUsername() =>
      _rememberUsername ? RememberedUsername.save(_emailTextFieldController.text) : RememberedUsername.clear();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _userDataProvider = Provider.of<UserDataProvider>(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!_userDataProvider.isLoading) {
      if (_userDataProvider.isLoggedIn) {
        return buildLoggedInWidget(context);
      } else {
        return buildLoginWidget();
      }
    }

    return Container(
      constraints: BoxConstraints(maxWidth: 100, maxHeight: 100),
      child: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.secondary)),
    );
  }

  Widget buildLoggedInWidget(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Logged in as',
            style: Theme.of(context).brightness == Brightness.dark ? titleMediumDark : titleMediumLight,
          ),
          const SizedBox(height: 8),
          buildUserProfileTile(context),
        ],
      ),
    );
  }

  /// Parses username by removing trailing spaces and characters + making all
  /// letters lowercase
  /// (necessary due to the way SSO is currently set up since it only check if
  /// the first characters of the input are a valid username, irrespective of
  /// trailing characters and capitaliation, which can lead to usernames
  /// displaying very weirdly in our app (e.g., mixed capitalizatio and random
  /// trailing characters if input in that manner))
  static String parseUsername(String username) {
    username = username.toLowerCase();
    RegExpMatch? match = RegExp(r'ucsd.edu').firstMatch(username);
    if (match != null) {
      return username.substring(0, match.end);
    } else {
      return username;
    }
  }

  Widget buildUserProfileTile(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: <Widget>[
        const Icon(Icons.check_circle, color: toggleActiveColor, size: 14),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _userDataProvider.userProfileModel.username != null
                ? parseUsername(_userDataProvider.userProfileModel.username!)
                : "",
            style: (isDark ? bodyMediumDark : bodyMediumLight).copyWith(
              fontSize: 20,
              color: isDark ? darkPrimaryColor2 : lightPrimaryColor,
            ),
          ),
        ),
        const SizedBox(width: 12),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: actionButtonBackgroundColor,
            foregroundColor: lightPrimaryColor,
            elevation: 0,
            minimumSize: const Size(104, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text('Log out', style: labelLargeStyleLight.copyWith(color: lightPrimaryColor)),
          onPressed: () => executeLogout(),
        ),
      ],
    );
  }

  Future<void> executeLogout() async {
    _passwordTextFieldController.clear();
    await _userDataProvider.logout(clearChatHistory: true);

    /// Logging out ends the session, not the preference: the email stays
    /// filled in for the next sign-in, which is the point of MA-777.
    final remembered = await RememberedUsername.read();
    if (!mounted) return;
    _emailFieldTouched = false;
    _emailTextFieldController.value = TextEditingValue(
      text: remembered ?? '',
      selection: TextSelection.collapsed(offset: remembered?.length ?? 0),
    );
    setState(() => _rememberUsername = remembered != null);
  }

  Widget buildLoginWidget() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? darkPrimaryColor2 : lightPrimaryColor;
    final descriptiveColor = isDark ? descriptiveTextColorDark : descriptiveTextColorLight;
    final linkColor = isDark ? linkTextColorDark : linkTextColorLight;
    final fieldStyle = (isDark ? bodyMediumDark : bodyMediumLight).copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w400,
      color: textColor,
    );
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: isDark ? listTileDividerColorDark : listTileDividerColorLight, width: 0.8),
    );
    InputDecoration fieldDecoration(String hint, {Widget? suffixIcon}) => InputDecoration(
      hintText: hint,
      hintStyle: fieldStyle.copyWith(color: descriptiveColor),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      constraints: const BoxConstraints(minHeight: 56),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: linkColor, width: 1.5)),
      suffixIcon: suffixIcon,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Single Sign-On', style: isDark ? titleMediumDark : titleMediumLight),
          const SizedBox(height: 12),
          Semantics(
            label: 'UCSD email',
            child: TextField(
              style: fieldStyle,
              decoration: fieldDecoration('UCSD email'),
              keyboardType: TextInputType.emailAddress,
              controller: _emailTextFieldController,
              onChanged: (_) => _emailFieldTouched = true,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            label: 'Password',
            child: TextField(
              style: fieldStyle,
              decoration: fieldDecoration(
                'Password',
                suffixIcon: IconButton(
                  tooltip: _passwordObscured ? 'Show password' : 'Hide password',
                  icon: Icon(_passwordObscured ? Icons.visibility_off : Icons.visibility, color: descriptiveColor),
                  onPressed: () => _toggle(),
                ),
              ),
              obscureText: _passwordObscured,
              controller: _passwordTextFieldController,
            ),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: InkWell(
              onTap: () => _setRememberUsername(!_rememberUsername),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 20,
                    height: 44,
                    child: Checkbox(
                      value: _rememberUsername,
                      activeColor: linkColor,
                      checkColor: lightTextColor,
                      side: BorderSide(color: descriptiveColor, width: 1.5),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (value) => _setRememberUsername(value ?? false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Remember username', style: fieldStyle.copyWith(fontSize: 16, color: descriptiveColor)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: actionButtonBackgroundColor,
                foregroundColor: lightPrimaryColor,
                elevation: 0,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text('Sign in', style: labelLargeStyleLight.copyWith(color: lightPrimaryColor)),
              onPressed: _userDataProvider.isLoading
                  ? null
                  : () async {
                      await _persistRememberedUsername();
                      _userDataProvider
                          .manualLogin(_emailTextFieldController.text, _passwordTextFieldController.text)
                          .then((isLoggedIn) {
                            if (!isLoggedIn) {
                              showDialog(
                                context: context,
                                builder: (context) {
                                  return AlertDialogWidget(
                                    type: MessageTypeConstants.ERROR,
                                    icon: Icons.block_flipped,
                                    title: LoginConstants.LOGIN_FAILED_TITLE,
                                    description: LoginConstants.LOGIN_FAILED_DESC,
                                    onClose: () {
                                      Navigator.of(context).pop();
                                    },
                                  );
                                },
                              );
                            }
                          });
                    },
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: linkColor,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text(
                'Forgot password?',
                style: fieldStyle.copyWith(fontSize: 16, color: linkColor, fontWeight: FontWeight.w500),
              ),
              onPressed: () async {
                try {
                  String link = 'https://acms.ucsd.edu/students/accounts-and-passwords/index.html';
                  await launchUrl(Uri.parse(link), mode: LaunchMode.inAppBrowserView);
                } catch (e) {
                  // an error occurred, do nothing
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // Toggles the password show status
  void _toggle() {
    setState(() {
      _passwordObscured = !_passwordObscured;
    });
  }

  showAlertDialog(BuildContext context) {
    // set up the AlertDialog
    AlertDialog alert = AlertDialog(
      titlePadding: EdgeInsets.fromLTRB(5, 5, 0, 0),
      contentPadding: EdgeInsets.fromLTRB(0, 5, 0, 20),
      backgroundColor: Color(0xFFE6EFF5),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Color(0xFF00629B)),
        borderRadius: BorderRadius.all(Radius.circular(5.0)),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Icon(
              Icons.info_outline,
              color: Theme.of(context).brightness == Brightness.dark ? linkTextColorDark : linkTextColorLight,
            ),
            flex: 1,
          ),
          Expanded(
            child: Text(
              LoginConstants.LOGIN_FAILED_TITLE,
              textAlign: TextAlign.left,
              style: Theme.of(context).brightness == Brightness.dark
                  ? TextStyle(
                      color: linkTextColorDark,
                      fontFamily: 'Brix Sans',
                      fontWeight: FontWeight.w700,
                      fontSize: 18.0,
                    )
                  : TextStyle(
                      color: linkTextColorLight,
                      fontFamily: 'Brix Sans',
                      fontWeight: FontWeight.w700,
                      fontSize: 18.0,
                    ),
            ),
            flex: 7,
          ),
          Expanded(
            child: IconButton(
              icon: Icon(
                Icons.close,
                color: Theme.of(context).brightness == Brightness.dark ? linkTextColorDark : linkTextColorLight,
              ),
              alignment: Alignment.topRight,
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            flex: 2,
          ),
        ],
      ),
      content: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6, // Set max height to 60% of screen height
        ),
        child: SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 1, child: Container()),
              Expanded(
                flex: 6,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      LoginConstants.LOGIN_FAILED_DESC,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        color: linkTextColorLight,
                        fontFamily: 'Source Sans Pro',
                        fontWeight: FontWeight.w400,
                        fontSize: 12.0,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(flex: 1, child: Container()),
            ],
          ),
        ),
      ),
    );

    // show the dialog
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return alert;
      },
    );
  }
}
