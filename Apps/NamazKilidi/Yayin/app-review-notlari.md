# App Review notları

App Store Connect > Uygulama > Sürüm > "App Review Information" > Notes alanına yapıştırılacak metin (İngilizce). Köşeli parantezleri gönderimden önce doldurun.

---

Vakit Geldi shows Islamic prayer times and, if the user chooses, blocks apps they pick during each prayer time so they can pray.

**Screen Time / Family Controls**
- The app uses the Family Controls, Managed Settings and Device Activity frameworks only to shield apps the user selects with FamilyActivityPicker during prayer-time windows. The app never sees which apps were selected (opaque tokens) and no Screen Time data leaves the device.
- Individual use: authorization with `.individual`. The user can unlock early by marking the prayer as done, or with a limited emergency unlock.
- Family mode (optional): a parent can manage the prayer lock of their child aged 13 to 17 who is a child account in the parent's Apple Family Sharing group. On the child's device the app requests `.child` authorization, which the parent approves with their own Apple Account. The parent only sets the lock schedule (which prayers, how long before and after prayer time, strict mode, pause); app selection stays on the child's device.

**Age**
- The app is for users aged 13 and over. An age screen is shown on first launch; the date of birth is not stored. Family mode is also limited to children aged 13 to 17.

**Data, accounts and deletion**
- There is no account and no sign-up. The developer runs no server and uses no analytics, tracking or advertising.
- Prayer records, settings and the selected apps stay on the device. For weather, maps and city search, approximate coordinates or the typed city name go only to Apple services. Optional family mode (family name, display names, child lock schedules, shared Quran reading (hatim) progress, iftar lock setting) is shared only between invited family members through Apple's iCloud sharing (CloudKit private and shared databases). The developer cannot access this data.
- Users can delete all their data in the app: Settings > "Delete my data". This deletes all local data, removes all shields and schedules, revokes Screen Time authorization, and deletes the user's own family records in iCloud (and closes the family if they created it).

**How to review**
- The lock needs a real device; Screen Time shields do not work in the Simulator.
- Individual lock: Settings > "Set up the lock" > allow Screen Time > pick apps. The shield appears during the window set in Settings > "Lock window" (up to 30 minutes before and up to 60 minutes after each prayer time). The Times tab shows the next prayer time.
- Family mode needs two devices and an Apple Family Sharing group with a child account aged 13 to 17: Settings > "Family mode" > "Set up family" > "Add child", then "Invite to family". On the child's device accept the invite, choose "Child (13–17)", then "Request parental approval".
- Privacy policy (9 languages): https://kirshken.github.io/kilit-ailesi/gizlilik/

**Qibla compass**
- The Qibla tab opens on a map with a line from the user's location to the Kaaba; the compass is the second option. The compass works best outdoors and needs location permission. Near metal or a computer the app still shows the arrow but warns that the direction is approximate. This is expected; move a few meters away. "Check with the Sun" works only in daytime.

Contact: [ad soyad, telefon, e-posta]
