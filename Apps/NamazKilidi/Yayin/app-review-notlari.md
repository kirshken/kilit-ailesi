# App Review notları

App Store Connect > Uygulama > Sürüm > "App Review Information" > Notes alanına yapıştırılacak metin (İngilizce). Köşeli parantezleri gönderimden önce doldurun.

---

Namaz Kilidi shows Islamic prayer times and, if the user chooses, blocks apps they pick during each prayer time so they can pray.

**Screen Time / Family Controls**
- The app uses the Family Controls, Managed Settings and Device Activity frameworks only to shield apps the user selects with FamilyActivityPicker during prayer-time windows. The app never sees which apps were selected (opaque tokens) and no Screen Time data leaves the device.
- Individual use: authorization with `.individual`. The user can unlock early by marking the prayer as done, or with a limited emergency unlock.
- Family mode (optional): a parent can manage the prayer lock of their child aged 13 to 17 who is a child account in the parent's Apple Family Sharing group. On the child's device the app requests `.child` authorization, which the parent approves with their own Apple Account. The parent only sets the lock schedule (which prayers, start offset, duration, pause); app selection stays on the child's device.

**Age**
- The app is for users aged 13 and over. An age screen is shown on first launch; the date of birth is not stored. Family mode is also limited to children aged 13 to 17.

**Data, accounts and deletion**
- There is no account and no sign-up. The developer runs no server and uses no analytics, tracking or advertising.
- Personal data stays on the device. Optional family mode (family name, display names, child lock schedules, shared Quran reading (hatim) progress, iftar lock setting) is shared only between invited family members through Apple's iCloud sharing (CloudKit private and shared databases). The developer cannot access this data.
- Users can delete all their data in the app: Settings > "Verilerimi sil" (Delete my data). This deletes all local data, removes all shields and schedules, revokes Screen Time authorization, and deletes the user's own family records in iCloud (and closes the family if they created it).

**How to review**
- The lock needs a real device; Screen Time shields do not work in the Simulator.
- Individual lock: Settings > Kilidi kur (Set up lock) > allow Screen Time > pick apps. To see a shield without waiting for a prayer time, set "Kilit zamanı" (lock time) so the lock starts before the current prayer time, or wait for the next prayer.
- Family mode needs two devices and an Apple Family Sharing group with a child account aged 13 to 17: Settings > Aile > create family > invite > on the child's device accept the invite, choose "Çocuk", then "Ebeveyn onayını iste" (request parent approval).
- Privacy policy (9 languages): https://kirshken.github.io/kilit-ailesi/gizlilik/

Contact: [ad soyad, telefon, e-posta]
