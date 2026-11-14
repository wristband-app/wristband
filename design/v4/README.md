# Wristband v4 UI spec

Exported from the design canvas. Each `screens/*.dc.html` file is one artboard: HTML with inline styles. Treat the values in it (sizes, colours, spacing, copy) as the spec. The `<script type="text/x-dc">` block at the bottom holds sample data and interaction logic for the prototype, not production code.

Screens are 390 x 844 (iPhone). Read V4System, V4Motion and V4States before building anything.

| File | Screen | Feature |
|---|---|---|
| screens/V4Splash.dc.html | A00 Launch | F1 Auth |
| screens/V4Intro1.dc.html | A01 Intro: collect |  |
| screens/V4Intro2.dc.html | A02 Intro: rate and rank |  |
| screens/V4Intro3.dc.html | A03 Intro: friends |  |
| screens/V4Welcome.dc.html | A04 Create account | F1 Auth |
| screens/V4SignUp.dc.html | A05 Sign up with email | F1 Auth |
| screens/V4Verify.dc.html | A06 Verify email | F1 Auth |
| screens/V4SignIn.dc.html | A07 Sign in | F1 Auth |
| screens/V4Forgot.dc.html | A08 Reset password | F1 Auth |
| screens/V4Username.dc.html | A09 Username | F1 Auth |
| screens/V4Photo.dc.html | A10 Photo and name | F9 Onboarding |
| screens/V4Artists.dc.html | A11 Favourite artists | F9 Onboarding |
| screens/V4City.dc.html | A12 City | F9 Onboarding |
| screens/V4Friends.dc.html | A13 Find friends | F9 Onboarding |
| screens/V4Notify.dc.html | A14 Notifications | F9 Onboarding |
| screens/V4Ready.dc.html | A15 First wristband | F9 Onboarding |
| screens/V4Home.dc.html | B01 Feed | F7 Social feed |
| screens/V4SearchStart.dc.html | B02 Search | F2 Events and search |
| screens/V4Search.dc.html | B03 Search results | F2 Events and search |
| screens/V4Filters.dc.html | B04 Sort and filter | F11 Discovery extras |
| screens/V4Artist.dc.html | B05 Artist | F11 Discovery extras |
| screens/V4Tour.dc.html | B06 Tour | F11 Discovery extras |
| screens/V4Festival.dc.html | B07 Festival schedule | F11 Discovery extras |
| screens/V4Event.dc.html | B08 Event | F3 Event detail |
| screens/V4Log.dc.html | B09 Log and rate | F4 Log and collect |
| screens/V4Reveal.dc.html | B10 Collected | F4 Log and collect |
| screens/V4Share.dc.html | B11 Share | F8 Share to story |
| screens/V4Lineup.dc.html | B12 Lineup | F6 Lineup |
| screens/V4Profile.dc.html | B13 Profile and collection | F5 Profile and wristbands |
| screens/V4Ticket.dc.html | B14 Wristband | F5 Profile and wristbands |
| screens/V4Activity.dc.html | B15 Activity | F7 Social feed |
| screens/V4Friend.dc.html | B16 Friend | F7 Social feed |
| screens/V4Settings.dc.html | B17 Settings | F10 Settings and account |
| screens/V4EditProfile.dc.html | B18 Edit profile | F10 Settings and account |
| screens/V4Account.dc.html | B19 Email and password | F10 Settings and account |
| screens/V4Delete.dc.html | B20 Delete account | F10 Settings and account |
| screens/V4LabSheet.dc.html | Prototype · drag the Log sheet | Reference: gesture behaviour |
| screens/V4LabDeck.dc.html | Prototype · swipe the wristband deck | Reference: gesture behaviour |
| screens/V4System.dc.html | System | F0 Foundation (design system) |
| screens/V4Motion.dc.html | Interaction and motion | F0 Foundation (motion and haptics) |
| screens/V4States.dc.html | States | F12 States and polish |
| screens/Lockups.dc.html | Logo lockups (concept 04 type + hand-drawn rings) | Brand reference |
| screens/BandColour.dc.html | Wristband colour: six restrained options | Brand reference |

## Notes
- The collectible is a "wristband" everywhere. "Ticket" only means a real Ticketmaster ticket.
- The file V4Ticket.dc.html is the Wristband detail screen; the filename is historical.
- Placeholder dark panels mark where artist photography goes.
- Links between screens (href="V4X.dc.html") show the intended navigation.
- BandColour.dc.html shows optional wristband colour approaches; the default is orange only.
