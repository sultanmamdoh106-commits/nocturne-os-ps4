# Nocturne OS — خارطة الطريق (PS4)

## 1. الوضع الحالي (ما هو موجود فعلاً)

- قاعدة: Alpine Linux 3.22 (x86_64) على PS4 Slim (firmware 9.00، Jailbreak).
- واجهة: XFCE4 + theme GTK "Windows11" (zayronxio) + wallpaper افتراضي + compositor معطّل.
- Xorg: driver `modesetting` + `SWcursor on` (إصلاح الخطوط السوداء).
- شبكة: dhcpcd (auto) + NetworkManager موجود.
- متصفح: Firefox (مع `LIBGL_ALWAYS_SOFTWARE=1` لإصلاح الخطوط السوداء).
- أدوات برمجة: gcc, g++, make, binutils, git, python3, nano, vim, mc (محفوظة).
- إعدادات: `/etc/nocturne/config.json` + سكربت `nocturne-apply`.
- Workspaces: مدمجة في XFCE (4 افتراضياً).
- لا يوجد حالياً: محرك exe، مدير متصفحات رسومي، shell Windows 11 كامل (فقط theme).

## 2. التحسينات حسب الأولوية

### أولوية 1 — محرك exe (Wine)
- تثبيت Wine (stable) + winetricks + dxvk (إن دعم).
- سكربتات: تثبيت، اختبار، إدارة prefixes.
- قيود: ليست كل exe ستعمل؛ ألعاب ثقيلة قد لا تعمل.

### أولوية 2 — Workspaces
- إضافة/حذف/إعادة تسمية/ترتيب.
- اختصارات لوحة مفاتيح.
- حفظ الإعدادات.

### أولوية 3 — الواجهة (Windows 11-like على XFCE)
- تحسين الأداء (تعطيل خدمات، compositor خفيف).
- خلفيات/أيقونات مفتوحة المصدر.
- قائمة ابدأ/بحث محسّن (xfce4-whiskermenu).

### أولوية 4 — مدير المتصفحات
- تثبيت بضغطة (Firefox/Chromium/Brave/Vivaldi) + تعيين افتراضي.

### أولوية 5 — الأداء على PS4
- swappiness, zram, GPU modesetting, تقليل services.

### أولوية 6 — تجربة المستخدم
- مدير ملفات، طرفية، مشغل وسائط، متجر تطبيقات، إشعارات، شاشة قفل.

## 3. القيود (PS4)

- PS4 أضعف من PC؛ ذاكرة مشتركة CPU/GPU (≈8GB utilisable less).
- Jailbreak: خطر حظر الحساب، تلف إذا أخطأت.
- Wine على PS4: تجربة، غير مضمون لجميع الألعاب.
- لا ندّعي 100% نجاح.

## 4. الملفات

- سكربتات: `scripts/exe/`, `scripts/workspaces/`, `scripts/browsers/`, `scripts/performance/`
- إعدادات: `configs/`
- هذا الملف: `docs/10-ROADMAP.md`

## 5. خطة الاختبار

- كل ميزة: تثبيت → تشغيل → تحقق (yes/no) → rollback إذا فشل.
- لا اختبار تلقائي على PS4 من VM؛ يعتمد على المستخدم.

## 6. تحذيرات

- احفظ نسخة احتياطية من rootfs.ext4 قبل التغيير.
- لا تستخدم حساب PSN (خطر حظر).
- Wine قد يكسر prefixes؛ استخدم prefixes منفصلة.
- حقوق النسخ: استخدم برمجيات مفتوحة المصدر فقط.