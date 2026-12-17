# Student ID Card Design

## Goal

Match the physical card's information grouping: keep the photo, name, and affiliation on the front; place important phone numbers and TSN above the barcode on the back. TSN is the sole identifier and must always have a visible section on the back.

## Back Layout

Place “tap to flip” to the right of the barcode in the same row. Put TSN in the empty column immediately to the right of the lifeline. Use the following positions when three readable columns fit; each contact has its label above its number.

| Position | Detail | Number |
| --- | --- | --- |
| Row 1, left | UC San Diego Police | 858-534-4357 |
| Row 1, center | Emergency | 911, emphasized |
| Row 1, right | Community Svc. Off. Escort | 858-534-9255 |
| Row 2, left | Counseling and Psychological Svcs | 858-249-0030 (current app value) |
| Row 2, center | Campus Emergency Status | 888-308-8273 |
| Row 2, right | Sexual Assault Resource Center | 858-534-5793 |
| Row 3, left | Suicide & Crisis Lifeline | 988 |
| Row 3, center | TSN | API value |

The photo prints 858-534-3755 for counseling, which differs from the app; retain the app's existing value. Use 988, confirmed by [SAMHSA](https://www.samhsa.gov/find-help/988), with the lifeline occupying one contact column.

Below the contacts and TSN, place a full-width divider, then:

- **Left, expanded area:** barcode on white, with its printed number directly beneath. Place the scanning instruction above the row; both it and the barcode open the scanning dialog.
- **Right, same row as the barcode:** “tap to flip”, replacing the website link. Allow its label to wrap at larger text sizes.

For two columns, use rows Police/Emergency, Escort/Counseling, Campus Emergency Status/Sexual Assault, then Lifeline/TSN. For one column, use that same reading order, with TSN directly below the lifeline. Leave unused cells in the final row empty. Left-align text, allow full wrapping and variable row heights, and retain emphasis on 911. The barcode and flip control remain below this section at every screen size.

The physical card's ownership notice, magnetic stripe, registration dots, printed serial number, and mailbox return instructions have no digital placement. PID is excluded as requested.

## Implementation Plan

1. **Separate the two sides.** Extract front and back content builders. Preserve the front's identity and academic details, with “tap to flip” at the bottom right on the line below the affiliation. Place the back's flip control to the right of the barcode in the same row. Give both controls adequate touch targets (at least 44px on iOS, 48px on Android) and accessible labels identifying the destination side.

2. **Move the barcode to the back.** Reuse the existing barcode widget, its printed number, and the expanded scanning dialog. Move barcode-specific loading, unavailable, and error states with it; keep TSN and contacts visible when the barcode cannot be displayed. Follow the placement above; fill the barcode section's available width, black on white. Give the dialog's close button an accessible name.

3. **Always show the TSN section.** Use the existing user-profile API (`USER_ENDPOINT/profile`): the user-provided response confirms a string `pid` field, which is displayed as TSN. Preserve a valid TSN during refreshes. Update provider usability and card-level loading/error handling so the back and TSN section remain accessible when barcode, name, or photo fail. With no retained TSN, show loading while fetching, then a missing-data/error state and profile-specific retry if TSN cannot be retrieved. With a retained TSN, keep displaying it and offer retry if the refresh fails or omits TSN. Retry must work independently of photo/name recovery. Clear retained data when the user signs out or changes accounts.

4. **Group the phone numbers.** Implement the explicit contact positions and TSN cell above, followed by the divider, barcode, and flip control. Use three, two, or one columns according to available width and text size. Allow full wrapping and natural height; use the home page's scrolling.

5. **Prepare for the future contacts API.** Keep contact values and placement order in a structured list separate from rendering. A future AWS Lambda API will replace that data source while preserving the layout.

6. **Validate the result.** Check both flip directions and control placement, barcode loading/unavailable/rendering states, scanning-dialog behavior, TSN loading and retry states, and account changes. Test a valid TSN with failed barcode/name/photo, a missing TSN with a valid barcode and failed photo, and a retained TSN during a failed or incomplete refresh. Verify ordering in all three contact-column layouts, touch targets, accessible labels, and full contact text at 320px width and larger text sizes in light and dark mode. Manually verify scanning with a real reader. Format changed Dart files and run focused checks.

## Completion Criteria

- Front shows identity details and “tap to flip” at the bottom right below the affiliation.
- Back follows the specified contact positions, with TSN beside the lifeline (below it on narrow screens) and the barcode and flip control below.
- A profile response containing TSN displays the actual value; partial failures keep the TSN section and its retry reachable.
- A valid TSN remains displayed during refreshes, including failed or incomplete refreshes, until sign-out or an account change.
- TSN retry requests the profile even when photo/name recovery is also needed.
- Contact information remains readable without clipping.
- Flip controls and the scanning dialog are accessible; loading states remain accurate.
- Links use the app's light/dark colors and consistent typography; body text and links meet 4.5:1 contrast in both themes.
- Barcode rendering/dialog checks pass, and scanning succeeds with a real reader.

## Validation Results

- All six implementation steps are complete, with a separate commit for each step.
- 35 focused tests pass: TSN mapping/recovery/session handling, front/back layout (including 320px width at 200% text size), accessibility, scanning dialogs, theme contrast, link behavior, and existing home scrolling.
- Static analysis reports no issues in the seven changed Dart files; formatting and whitespace checks pass.
- The user confirmed that the narrower inline barcode in the side-by-side layout scans with a real reader; the expanded scanning view was also confirmed.
- The TSN source is the user-confirmed string `pid` from the user-profile response. The current 988 lifeline is verified against SAMHSA's linked guidance.
