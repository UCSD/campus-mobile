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
  var _rememberUsername = false;

  /// PROVIDERS
  late UserDataProvider _userDataProvider;

  /// SERVICES
  final _rememberedUsernameService = RememberedUsernameService();

  final _emailTextFieldController = TextEditingController();
  final _passwordTextFieldController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadRememberedUsername();
  }

  /// Prefills the email field with the previously remembered username when
  /// "Remember Username" was enabled during an earlier login.
  Future<void> _loadRememberedUsername() async {
    final bool enabled = await _rememberedUsernameService.readOptIn();
    final String? rememberedUsername = enabled ? await _rememberedUsernameService.read() : null;
    if (!mounted) return;
    setState(() {
      _rememberUsername = enabled;
      _emailTextFieldController.text = rememberedUsername ?? '';
    });
  }

  @override
  void dispose() {
    _emailTextFieldController.dispose();
    _passwordTextFieldController.dispose();
    super.dispose();
  }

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
      padding: const EdgeInsets.fromLTRB(15.0, 15.0, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'LOGGED IN AS:',
            style: Theme.of(context).brightness == Brightness.dark ? titleMediumDark : titleMediumLight,
          ),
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
    return ListTile(
      leading: Icon(Icons.check_circle, color: Colors.green),
      title: Transform.translate(
        offset: Offset(-24, 0),
        child: Text(
          _userDataProvider.userProfileModel.username != null
              ? parseUsername(_userDataProvider.userProfileModel.username!)
              : "",
          style: bodyMediumLight,
        ),
      ),
      trailing: TextButton(
        style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.surface),
        child: Text('LOG OUT', style: TextStyle(decoration: TextDecoration.underline)),
        onPressed: () => executeLogout(),
      ),
    );
  }

  Future<void> executeLogout() async {
    _passwordTextFieldController.clear();
    _emailTextFieldController.clear();
    await _userDataProvider.logout(clearChatHistory: true);
    if (!mounted) return;
    final bool enabled = await _rememberedUsernameService.readOptIn();
    final String? rememberedUsername = enabled ? await _rememberedUsernameService.read() : null;
    if (!mounted) return;
    setState(() {
      _rememberUsername = enabled;
      _emailTextFieldController.text = rememberedUsername ?? '';
    });
  }

  Widget buildLoginWidget() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(15.0, 15.0, 15.0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('SINGLE SIGN-ON', style: Theme.of(context).textTheme.titleMedium),
          SizedBox(height: 10),
          TextField(
            style: TextStyle(fontFamily: 'Brix Sans', fontWeight: FontWeight.w400, color: const Color(0xFF737373)),
            decoration: InputDecoration(
              hintText: 'UCSD Email',
              hintStyle: TextStyle(color: Theme.of(context).colorScheme.secondary),
              border: OutlineInputBorder(),
              focusedBorder: new OutlineInputBorder(
                borderSide: new BorderSide(color: Theme.of(context).colorScheme.secondary),
              ),
              labelText: 'UCSD Email',
              labelStyle: TextStyle(color: ucLabelColor),
            ),
            keyboardType: TextInputType.emailAddress,
            controller: _emailTextFieldController,
          ),
          SizedBox(height: 10),
          TextField(
            style: TextStyle(fontFamily: 'Brix Sans', fontWeight: FontWeight.w400, color: const Color(0xFF737373)),
            decoration: InputDecoration(
              hintText: 'Password',
              hintStyle: TextStyle(color: Theme.of(context).colorScheme.secondary),
              suffixIcon: IconButton(
                icon: Icon(
                  // Based on passwordObscured state choose the icon
                  _passwordObscured ? Icons.visibility_off : Icons.visibility,

                  // TODO: Change color to improve its visibility in dark theme. - December 2025
                  color: Theme.of(context).iconTheme.color,
                ),
                onPressed: () => _toggle(),
              ),
              border: OutlineInputBorder(),
              focusedBorder: new OutlineInputBorder(
                borderSide: new BorderSide(color: Theme.of(context).colorScheme.secondary),
              ),
              labelText: 'Password',
              labelStyle: TextStyle(color: ucLabelColor),
            ),
            obscureText: _passwordObscured,
            controller: _passwordTextFieldController,
          ),
          SizedBox(height: 10),
          _buildRememberUsernameCheckbox(),
          SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 41,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: actionButtonBackgroundColor),
                    child: Text(
                      'Sign In',
                      style: TextStyle(
                        fontFamily: 'Brix Sans',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).textTheme.labelLarge!.color,
                      ),
                    ),
                    onPressed: _userDataProvider.isLoading ? null : _handleSignIn,
                  ),
                ),
              ),
              SizedBox(width: MediaQuery.of(context).size.width * 0.1),
              Expanded(
                child: GestureDetector(
                  child: Text(
                    'Forgot password?',
                    style: TextStyle(
                      fontFamily: 'Brix Sans',
                      fontWeight: FontWeight.w400,
                      fontSize: 17,
                      decoration: TextDecoration.underline,
                      color: Theme.of(context).textTheme.labelLarge!.color,
                    ),
                    textAlign: TextAlign.right,
                  ),
                  onTap: () async {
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

  /// Stores or clears the remembered username when signing in, then logs in.
  /// Password handling and authentication are left untouched in
  /// [UserDataProvider.manualLogin].
  Future<void> _handleSignIn() async {
    final String username = _emailTextFieldController.text.trim();
    if (_rememberUsername && username.isNotEmpty) {
      await _rememberedUsernameService.writeOptIn(true);
      await _rememberedUsernameService.write(username);
    } else {
      await _rememberedUsernameService.clear();
    }
    if (!mounted) return;
    _userDataProvider.manualLogin(_emailTextFieldController.text, _passwordTextFieldController.text).then((isLoggedIn) {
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
  }

  Future<void> _setRememberUsername(bool remember) async {
    if (!mounted) return;
    setState(() {
      _rememberUsername = remember;
    });
    if (!remember) {
      await _rememberedUsernameService.clear();
    }
  }

  Widget _buildRememberUsernameCheckbox() => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: _rememberUsername,
    onChanged: (bool? value) => _setRememberUsername(value ?? false),
    title: Text(
      'Remember Username',
      style: TextStyle(
        fontFamily: 'Brix Sans',
        fontWeight: FontWeight.w400,
        fontSize: 16,
        color: Theme.of(context).textTheme.labelLarge!.color,
      ),
    ),
  );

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
