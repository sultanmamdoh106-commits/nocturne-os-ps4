# خطة اختبار (PS4)

1. **الوقت/اللغة**: `date` → 2026، Asia/Riyadh. ساعة 12 في panel.
2. **Firefox**: تشغيل → لا خطوط سوداء.
3. **Theme**: `ls /usr/share/themes/Windows11` موجود.
4. **Wine**: `install-wine.sh` → `test-exe.sh notepad.exe` → نافذة تظهر.
5. **Workspaces**: `manage-workspaces.sh set-count 6` → 6 صفحات.
6. **الأداء**: `tune-ps4.sh` → `free -h` (zram).
7. **المتصفحات**: `install-browser.sh chromium` → chromium يفتح.

 rollback: احتفظ بنسخة rootfs.ext4 (0.9.10) قبل التغيير.