import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/remembered_username.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class OnboardingLogin extends StatefulWidget {
  @override
  _OnboardingLoginState createState() => _OnboardingLoginState();
}

class _OnboardingLoginState extends State<OnboardingLogin> {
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
    _userDataProvider = context.watch();
  }

  late final _screenWidth = MediaQuery.sizeOf(context).width;
  late final _screenHeight = MediaQuery.sizeOf(context).height;

  @override
  Widget build(BuildContext context) =>
      // This improves colors and styling of the status bar text
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.black,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light, // for iOS
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: lightOnboardingScreen,
          body: _userDataProvider.isLoading
              ? const Center(
                  child: const CircularProgressIndicator(
                    valueColor: const AlwaysStoppedAnimation<Color>(darkAccentColor),
                  ),
                )
              : SingleChildScrollView(
                  child: Container(
                    height: _screenHeight,
                    decoration: const BoxDecoration(
                      image: const DecorationImage(
                        image: const AssetImage("assets/images/login-background.png"),
                        fit: BoxFit.cover, // Ensure the image covers the entire screen
                      ),
                    ),
                    child: SafeArea(child: _buildLoginWidget()),
                  ),
                ),
        ),
      );

  Widget _buildLoginWidget() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center, // Align items at the top
      crossAxisAlignment: CrossAxisAlignment.center, // Center items horizontally
      children: <Widget>[
        const Spacer(flex: 3),

        // UCSD Logo
        Flexible(
          flex: 0,
          child: FractionallySizedBox(
            widthFactor: 0.78055556,
            child: Image.asset('assets/images/UCSanDiegoLogo-Blue.png'),
          ),
        ),
        const SizedBox(height: 44.0),

        // Welcome Heading
        const Flexible(
          flex: 0,
          child: const FractionallySizedBox(
            widthFactor: 0.725,
            child: const Text(
              "WELCOME TO THE UC SAN DIEGO MOBILE APP",
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: "Refrigerator Deluxe",
                fontSize: 34.5,
                height: 0.9333, // line height: 20px
                fontWeight: FontWeight.w900,
                color: const Color(0xFF182B49), // Subheading color
              ),
            ),
          ),
        ),
        const SizedBox(height: 12.5),

        // Description Text
        const Flexible(
          flex: 0,
          child: const FractionallySizedBox(
            widthFactor: 0.64722222,
            child: const Text(
              // TODO: the font here seems a bit light. Might need to swap that out later - December 2025
              "Your personalized gateway to campus life, events, news and more.",
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Brix Sans',
                fontWeight: FontWeight.w400,
                fontSize: 18,
                letterSpacing: 2.2,
                height: 1.2778, // line height: ~26px
                color: const Color(0xFF182B49), // Foreground body color
              ),
            ),
          ),
        ),
        const SizedBox(height: 35.0),

        // UCSD Email Input
        _buildEmailField(),
        const SizedBox(height: 18.5),

        // Password Input
        _buildPasswordField(),
        const SizedBox(height: 6.0),

        // Remember Username opt-in
        _buildRememberUsernameCheckbox(),
        const SizedBox(height: 6.0),

        // SIGN IN and Forgot Password?
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: EdgeInsets.only(left: MediaQuery.of(context).size.width * ((1 - 0.74444444) / 2) + 6),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFCD00), // Yellow Button
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0.0,
                  fixedSize: () {
                    // calculate width using scaling ratio, then calculate height from width using aspect ratio
                    final width = _screenWidth * 0.24111111;
                    final height = width / 2.29268293;
                    return Size(width, height);
                  }(),
                ),
                child: Semantics(
                  button: true,
                  hint: 'press to login with your information inputted in above textfields',
                  child: const Text(
                    'SIGN IN',
                    style: const TextStyle(
                      fontFamily: 'Brix Sans',
                      fontSize: 18.0,
                      height: 1.195,
                      color: Colors.black, // Text color on button
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                onPressed: _userDataProvider.isLoading ? null : _handleSignIn,
              ),
            ),

            // the spacer in between sign in and forgot password
            // SizedBox(width: _screenWidth * 0.202),
            Flexible(
              child: Padding(
                padding: EdgeInsets.only(right: MediaQuery.of(context).size.width * ((1 - 0.74444444) / 2) + 6),
                child: GestureDetector(
                  child: Semantics(
                    hint: 'press to be redirected to the UCSD Password reset page',
                    child: const Text(
                      'Forgot Password?',
                      style: const TextStyle(
                        color: const Color(0xFF00629B),
                        height: 1.42857143,
                        decoration: TextDecoration.underline,
                        fontSize: 18.0,
                      ), // Light Blue
                    ),
                  ),
                  onTap: () async {
                    try {
                      // TODO: Update link to redirect to password reset - December 2025
                      String link = 'https://acms.ucsd.edu/students/accounts-and-passwords/index.html';
                      await launchUrl(Uri.parse(link), mode: LaunchMode.inAppBrowserView);
                    } catch (e) {
                      // an error occurred, do nothing
                    }
                  },
                ),
              ),
            ),
          ],
        ),

        ///////////////////////// Footer ////////////////////////////
        const Spacer(flex: 2),

        // Not affiliated text
        const Text(
          "Not affiliated with UC San Diego?",
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15.5,
            height: 1.42, // line height: 20px
            color: const Color(0xFF5D5E60), // Foreground body color
          ),
        ),
        const SizedBox(height: 12.0),

        // Skip This Step
        GestureDetector(
          child: Semantics(
            hint: 'press to skip the login process and use this app as a visitor',
            child: const Text(
              "SKIP THIS STEP",
              style: const TextStyle(
                color: const Color(0xFF182B49), // Subheading color
                fontFamily: 'Brix Sans',
                fontWeight: FontWeight.w700,
                fontSize: 16.5,
                height: 1.195, // line height: 16.73px
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          onTap: () async {
            Navigator.pushNamedAndRemoveUntil(context, RoutePaths.ONBOARDING_INITIAL, (_) => false);
          },
        ),

        const Spacer(),
      ],
    ),
  );

  // TODO: change the font for the password field (it's a lighter gray than what is currently there) - December 2025
  static Widget _buildInputField(
    InputDecoration decoration,
    TextEditingController controller, {
    TextInputType? keyboardType,
    bool obscureText = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10.0),
    child: Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: const [
          const BoxShadow(color: Colors.black26, blurRadius: 5, spreadRadius: 2.0, offset: const Offset(2.0, 2.0)),
        ],
      ),
      child: FractionallySizedBox(
        widthFactor: 0.74444444,
        child: TextField(
          style: const TextStyle(
            fontFamily: 'Brix Sans',
            textBaseline: TextBaseline.alphabetic,
            color: const Color(0xFF182B49), // Fixed color format with full opacity
            fontWeight: FontWeight.w400,
            fontSize: 18.0,
            height: 1.277, // line height: 23px
            letterSpacing: 1.2,
          ),
          decoration: decoration,
          keyboardType: keyboardType,
          controller: controller,
          obscureText: obscureText,
        ),
      ),
    ),
  );

  Widget _buildEmailField() => _buildInputField(
    const InputDecoration(
      border: InputBorder.none,
      hintText: 'UCSD Email',
      // I'm leaving this here in case we want a black border
      // focusedBorder: OutlineInputBorder(
      //   /*borderSide: BorderSide(
      //     color: Colors.black,
      //   ),*/
      //   borderRadius: BorderRadius.all(Radius.circular(5)),
      // ),
      // enabledBorder: OutlineInputBorder(
      //   /*borderSide: BorderSide(
      //     color: Colors.black,
      //   ),*/
      //   borderRadius: BorderRadius.all(Radius.circular(5)),
      // ),
      isDense: true,
      contentPadding: const EdgeInsets.only(left: 10, top: 7.0, bottom: 7.0),
      hintStyle: const TextStyle(color: Color(0xFF6A6B6D)),
    ),
    _emailTextFieldController,
    keyboardType: TextInputType.emailAddress,
  );

  Widget _buildPasswordField() => _buildInputField(
    InputDecoration(
      border: InputBorder.none,
      hintText: 'Password',
      suffixIconConstraints: const BoxConstraints(minWidth: 2, minHeight: 2),
      suffixIcon: Semantics(
        hint: 'press to toggle the visibility of your password field',
        child: IconButton(
          icon: Icon(
            _passwordObscured ? Icons.visibility_off : Icons.visibility,
            color: Theme.of(context).primaryColorDark,
          ),
          padding: const EdgeInsets.only(right: 10), // Remove padding
          constraints: const BoxConstraints(), // Remove constraints
          onPressed: _toggle,
        ),
      ),
      isDense: true,
      contentPadding: const EdgeInsets.only(left: 10, top: 7.0, bottom: 7.0),
      hintStyle: const TextStyle(color: Color(0xFF6A6B6D)),
    ),
    _passwordTextFieldController,
    obscureText: _passwordObscured,
  );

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
    _userDataProvider.manualLogin(_emailTextFieldController.text, _passwordTextFieldController.text).then((
      isLoggedIn,
    ) async {
      if (isLoggedIn) {
        Navigator.pushNamedAndRemoveUntil(context, RoutePaths.ONBOARDING_INITIAL, (_) => false);
      } else {
        showAlertDialog(context);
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

  Widget _buildRememberUsernameCheckbox() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10.0),
    child: FractionallySizedBox(
      widthFactor: 0.74444444,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _rememberUsername,
        onChanged: (bool? value) => _setRememberUsername(value ?? false),
        title: const Text(
          'Remember Username',
          style: TextStyle(fontFamily: 'Brix Sans', fontSize: 16.0, height: 1.2778, color: Color(0xFF182B49)),
        ),
      ),
    ),
  );

  void showAlertDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) => AlertDialogWidget(
        type: MessageTypeConstants.ERROR,
        icon: Icons.error_outline,
        title: LoginConstants.LOGIN_FAILED_TITLE,
        description: LoginConstants.LOGIN_FAILED_DESC,
        onClose: () {
          Navigator.of(context).pop(); // Close the dialog
        },
      ),
    );
  }
}
