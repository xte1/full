# AppCraft Studio — نسخة iOS جاهزة للبناء

هذا المستودع يحتوي على تطبيق iOS أصلي مبني بـ SwiftUI، وعلى مولّد للمشاريع التي يصممها المستخدم، وسير GitHub Actions لإنتاج IPA وAPK.

## ما الذي يعمل في هذه النسخة؟

- إنشاء المشاريع وحفظها محلياً بصيغة JSON.
- فتح المشروع وتبديل الشاشات وإضافة عناصر أساسية.
- Canvas بإحداثيات 390×844، تحديد العناصر وسحبها وتغيير الحجم من 8 مقابض.
- لوحة خصائص لتعديل النص والألوان والأبعاد والظهور والقفل.
- تراجع وإعادة حتى 100 خطوة.
- استيراد مشروع JSON أو ZIP يحوي `project.json`، وتصدير المشروع إلى ZIP.
- بلوكات تنفيذية للحدث عند النقر، تغيير/تعيين متغير، تغيير نص عنصر، تنبيه، والتخزين المحلي.
- معاينة تفاعلية داخل التطبيق للزر والنص وحقل الإدخال وToggle وSlider والصورة.
- رفع `project.json` إلى GitHub وتشغيل workflow لبناء IPA وAPK.
- مولّد SwiftUI وAndroid Views مبسط يبني الواجهات المعرفة في مخطط المشروع.

## ما ليس مكتملاً بعد؟

المخطط الأصلي يصف 32 نوع عنصر و78 بلوكاً، ومحرك محاكاة شامل، وتوقيع شهادات تلقائي. هذه الحزمة تنفّذ الأساس العملي المذكور أعلاه، لكنها **ليست بعد تنفيذاً كاملاً لكل الأنواع والبلوكات الـ78**. مولّد التطبيقات الحالي يترجم العناصر المرئية الأساسية؛ ولا يترجم كل أنواع البلوكات إلى منطق أصلي في Swift/Kotlin. كما أن بناء IPA يكون غير موقع افتراضياً.

## رفع الملفات من iPhone إلى GitHub

1. أنشئ مستودع GitHub جديداً.
2. فك ضغط `AppCraftStudio_Ready.zip` من تطبيق Files في الآيفون.
3. ارفع **محتويات المجلد** إلى جذر المستودع، ولا ترفع ملف ZIP وحده ولا تضع الملفات داخل مجلد متداخل.
4. تأكد أن يظهر في جذر المستودع: `project.yml` و`Sources/` و`tools/` و`.github/workflows/` و`build-input/`.
5. افتح تبويب Actions. أول بناء للتطبيق نفسه يعمل تلقائياً بعد رفع الملفات إلى الفرع `main` أو `master`.

## تنزيل IPA الخاص بـ AppCraft Studio

من GitHub افتح Actions ثم `Build AppCraft Studio IPA` ثم أحدث تشغيل، ونزّل artifact باسم `AppCraftStudio-unsigned-IPA`. يحتوي على IPA غير موقع.

## بناء تطبيق صممته داخل AppCraft

1. افتح التطبيق بعد تثبيته.
2. افتح تبويب `التصدير` ثم `إعداد المستودع والرمز`.
3. أدخل مالك المستودع، اسمه، الفرع (غالباً `main`) ورمز Fine-grained Personal Access Token.
4. امنح الرمز للمستودع صلاحيات `Contents: Read and write` و`Actions: Read and write`.
5. اضغط `بناء IPA + APK`. التطبيق يرفع `build-input/project.json` ثم يستدعي `build-all.yml`.
6. تابع GitHub Actions. بعد اكتمال المهمتين ستجد artifact للـIPA وartifact للـAPK.

## التوقيع والتثبيت

- ملف IPA الناتج غير موقع؛ يجب توقيعه بشهادة وملف Provisioning Profile صالحين أو عبر أداة توقيع متوافقة مع جهازك وطريقة التثبيت.
- APK الناتج من `assembleDebug` موقّع بمفتاح Debug التلقائي ومخصص للاختبار.
- هذا المشروع لا يحوّل iPhone إلى جهاز Xcode؛ التجميع الفعلي يحصل في macOS Runner على GitHub.

## متطلبات بناء AppCraft Studio

- XcodeGen (يُثبّت داخل GitHub Actions).
- Xcode على macOS Runner.
- ZIPFoundation 0.9.21 لإدارة ZIP من داخل تطبيق iOS.
- لا تحتاج إلى Mac محلياً عند استخدام GitHub Actions.

## ملفات مهمة

- `Sources/AppCraftStudio/` — كود تطبيق iOS.
- `tools/generate.py` — توليد SwiftUI وAndroid من project.json.
- `.github/workflows/build-appcraft.yml` — بناء AppCraft Studio نفسه إلى IPA.
- `.github/workflows/build-all.yml` — بناء المشروع الذي أنشأه المستخدم إلى IPA وAPK.
- `build-input/project.json` — مثال أولي للمشروع وفق المخطط المرفق.
