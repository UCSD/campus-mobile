# Triton Credits

The roster lives in `credits.json` beside this feature. V1 loads it as a bundled
asset; roster updates require an app release. For V2, replace the asset read in
`credit_data.dart` with a hosted JSON request. Keep the JSON schema and rendering
unchanged.

Each entry requires `feature`, `ideaOwner`, `devName`, and an ISO calendar `date`
(`YYYY-MM-DD`). Do not publish placeholders or guessed attribution. Entries
render newest first; entries on the same date keep their JSON order.

`devName` accepts a single string or a nonempty array of names, such as
`["Alice", "Bob", "Carol"]`. Names render in array order as "Alice, Bob, and Carol";
two names render as "Alice and Bob".

Date corrections are based on the first Triton Credits implementation
(`71ca34f4a`, October 26, 2026) and merged PRs: left margin (#2362), Staff ID
(#2364), and all cards hidden (#2367) on October 5, 2026; shuttle message
(#2359) on September 21, 2026; dining search (#2391) on November 2, 2026.
The waitlisted entry retains its first implementation date (`c243436b3`).

The following original entries are withheld until attribution and dates are
confirmed: Upcoming Schedule, Remove Duplicate Shuttle Stops, No Classes Found,
Extra Spaces at the Bottom of Web Cards, and Calendar Classes View. The first
four contained missing names; calendar PR #2441 was closed without merging,
so its close date cannot establish implementation in the app.
