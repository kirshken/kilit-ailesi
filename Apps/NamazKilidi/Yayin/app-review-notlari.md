# App Review notları

App Store Connect > Uygulama > Sürüm > "App Review Information" > Notes alanına yapıştırılacak metin (İngilizce, en fazla 4000 karakter). Derleme 9'un ekranlarına ve düğme adlarına göre yazıldı. İletişim bilgileri ayrı alanlarda.

```text
Vakit Geldi ("Time to Pray" in English) shows Islamic prayer times, the Qibla direction, the Quran and daily goals. If the user chooses, it also blocks apps they pick around each prayer time. No account or sign-in is needed. All features are free.

CHANGED SINCE THE BUILDS WE WITHDREW
- New interface with five tabs: Today, Quran, Qibla, Goals, Lock.
- New: Quran recitation audio and daily goals.
- The Qibla tab now opens on a map.
- The app no longer asks for a date of birth.

SCREEN TIME / FAMILY CONTROLS
- Family Controls, Managed Settings and Device Activity are used only to shield the apps the user selects with FamilyActivityPicker. The app receives opaque tokens, cannot see which apps were selected, and no Screen Time data leaves the device.
- Individual use: .individual authorization. To unlock early, tap "I prayed" on the shield once the prayer time has begun, or use the emergency unlock (3 a day after a 10-second wait; in Strict mode 1 a day after 30 seconds).
- Family mode (optional): a parent manages the prayer lock of their child aged 13 to 17, who has a child account in the parent's Apple Family Sharing group. The child's device requests .child authorization, which the parent approves with their own Apple Account. The parent sets only the schedule (prayers, minutes before and after, Strict mode, pause) and whether the child may change the app selection. The selection itself stays on the child's device.

HOW TO REVIEW THE LOCK
- Use a real device; shields do not work in the Simulator.
- Lock tab > "Set up the lock" > allow Screen Time > "Choose apps". This step is also offered, and can be skipped, during onboarding.
- The shield appears during the window shown in the Lock tab: up to 30 minutes before and 15 to 60 minutes after each prayer time. The Today tab lists the day's times.
- Before the prayer time begins, the shield's main button is "OK" and the lock stays on. This is intended.

HOW TO REVIEW FAMILY MODE
- Needs two devices signed in to iCloud and a Family Sharing group with a child account aged 13 to 17.
- Parent: Lock tab > "Family mode" > "Set up family" > "Add child", then "Invite to family".
- Child: accept the invite, choose "Child (13–17)" and the name, tap "Join", then "Request parental approval".

QIBLA
- The map shows a line from the user's location, or the chosen city, to the Kaaba. "Open compass" shows the live compass, which needs location permission and works best outdoors. Near metal or a computer it still shows the arrow and warns that it is approximate. This is expected. "Check with the Sun" works only in daytime.

AUDIO
- Quran tab > open a surah > "Listen". Playback continues in the background, which is why the app uses the audio background mode. The recordings are CC0 (public domain); they are streamed, or downloaded if the user chooses.

AGE
- For users aged 13 and over. The app does not ask for age or date of birth. Where the system reports that age assurance applies, it requests the age range from Apple's Declared Age Range API with a single age gate of 13. Users under 13 see an explanation screen instead of the app. The result stays on the device.

DATA AND DELETION
- No analytics, tracking or advertising, and the developer runs no server.
- Prayer records, settings and selected apps stay on the device. Approximate coordinates or a typed city name go only to Apple for weather, maps and city search. Quran text, translations and audio are downloaded from api.alquran.cloud and GitHub; no user information is included.
- Family data is shared only between invited members through CloudKit. The developer cannot access it.
- Settings > "Your data" > "Delete my data" erases local data, removes shields, revokes Screen Time authorization and deletes the user's family records in iCloud.
- Privacy policy (9 languages): https://kirshken.github.io/kilit-ailesi/gizlilik/
```
