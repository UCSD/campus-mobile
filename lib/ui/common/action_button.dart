import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:flutter/material.dart';

class ActionButton extends StatelessWidget {
  final String buttonText;
  final VoidCallback onPressed;
  final IconData? trailingIcon;
  final bool compact;
  final String? semanticsLabel;

  const ActionButton({
    Key? key,
    required this.buttonText,
    required this.onPressed,
    this.trailingIcon,
    this.compact = false,
    this.semanticsLabel,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      color: lightPrimaryColor,
      fontFamily: 'Brix Sans',
      fontSize: compact ? 14 : 18,
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
    );
    return TextButton(
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(actionButtonBackgroundColor),
        foregroundColor: compact ? const WidgetStatePropertyAll<Color>(lightPrimaryColor) : null,
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8)))),
        alignment: Alignment.centerLeft,
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: WidgetStatePropertyAll(compact ? const Size(64, 36) : Size.zero),
        tapTargetSize: compact ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
        visualDensity: compact ? VisualDensity.standard : null,
      ),
      child: Padding(
        padding: compact
            ? const EdgeInsets.symmetric(vertical: 6, horizontal: 10)
            : const EdgeInsets.symmetric(vertical: 12, horizontal: actionButtonHorizontalPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Text(buttonText, semanticsLabel: semanticsLabel, style: textStyle),
            if (trailingIcon != null) ...[
              const SizedBox(width: 8),
              Icon(trailingIcon, size: 18, color: lightPrimaryColor),
            ],
          ],
        ),
      ),
      onPressed: onPressed,
    );
  }
}
