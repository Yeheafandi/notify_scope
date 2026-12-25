# تعليمات التشغيل (مفصّلة)

الحزمة تعمل على **مرحلتين** لتعزل أي مشكلة:

- **المرحلة 1 (بدون Firebase):** القنوات، الإشعارات المحلية، تغيير اللغة، النقر على الإشعار.
- **المرحلة 2 (مع Firebase):** التوكن، المواضيع، رسائل Push، الرسائل والتطبيق مغلق.

لا تنتقل للمرحلة 2 قبل أن تنجح المرحلة 1.

---

## 0) المتطلبات (افحصها أولًا)

| المتطلب | كيف تفحصه | ماذا تفعل إن لم يتحقق |
|---|---|---|
| Flutter **3.44 أو أحدث** | `flutter --version` | `flutter upgrade` |
| Android SDK Platform **36** | `flutter doctor -v` (قسم Android toolchain) | Android Studio ← SDK Manager ← حدّد "Android 16 (API 36)" |
| تراخيص Android | `flutter doctor --android-licenses` | اقبل كل التراخيص بـ `y` |
| JDK 17 أو أحدث | `flutter doctor -v` يعرض Java | ثبّت Android Studio (يحمل JDK) |
| جهاز Android حقيقي | USB debugging مفعّل، ثم `flutter devices` | الجهاز الحقيقي أسهل من المحاكي |

يجب أن يكون قسم **Android toolchain** في `flutter doctor` بلا علامة ✗ قبل أن تكمل.

للمرحلة 2 فقط: **Node.js** (لتثبيت Firebase CLI) وحساب Google.

---

## 1) فكّ الضغط وتشغيل الاختبارات

```bash
unzip notify_scope_0.6.0.zip
cd notify_scope
flutter pub get
flutter analyze
flutter test
```

المتوقع: `flutter pub get` ينجح، و`flutter analyze` لا يعرض أخطاء، و`flutter test` ينجح.

إن ظهر `requires Flutter SDK >=3.44.0` فنفّذ `flutter upgrade`.

---

## 2) إنشاء مشروع Android للمثال

> المثال يأتي الآن مع مجلد `android` جاهزًا، والخطوة 3 منفّذة فيه. إن كان المجلد موجودًا فنفّذ `cd example` ثم `flutter pub get` وانتقل إلى **الخطوة 4**. الخطوتان 2 و3 لمن يريد معرّف تطبيق خاصًا به، أو لتطبيقه هو.

```bash
cd example
flutter create --org com.yourorg --platforms=android .
flutter pub get
```

- **النقطة `.` في آخر الأمر ضرورية** (تعني: أنشئ هنا).
- غيّر `yourorg` إلى اسم حقيقي بأحرف لاتينية صغيرة (مثل `com.ahmad`). معرّف التطبيق سيكون `com.yourorg.notify_scope_example` (الاسم الأخير يؤخذ من `pubspec.yaml`).
- **لا تضف `--overwrite` أبدًا**، فبدونه لا يستبدل Flutter ملفي `lib/main.dart` و`pubspec.yaml`.
- إن أخطأت في الاسم: احذف مجلد `android` وأعد الأمر. (إن كنت قد أعددت Firebase فأعده بعد ذلك.)
- إن ظهر الملف `example/test/widget_test.dart` فاحذفه (اختبار تطبيق العدّاد الافتراضي).

---

## 3) تفعيل desugaring في Gradle (إلزامي)

افتح `example/android/app/build.gradle.kts` وأجرِ **تعديلين فقط**:

**أ) داخل `compileOptions` أضف السطر الأول:**

```kotlin
    compileOptions {
        isCoreLibraryDesugaringEnabled = true      // <-- أضف هذا السطر
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
```

**ب) في آخر الملف (بعد كتلة `flutter { ... }`) أضف:**

```kotlin
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
```

لا تغيّر `compileSdk` فهو `flutter.compileSdkVersion` (= 36) وهذا ما تحتاجه الحزمة.

---

## 4) المرحلة 1: التشغيل بدون Firebase

```bash
flutter devices                 # انسخ معرّف جهازك
flutter run -d <معرّف_الجهاز>
```

أول بناء يستغرق عدة دقائق (يحمّل Gradle والمكتبات). وافق على إذن الإشعارات عند ظهوره.

ستظهر الشاشة وفيها `Firebase: NOT configured (stage 1: local only)`، وهذا **طبيعي في هذه المرحلة**.

افحص بالترتيب:

1. اضغط **Show local notification**: يظهر إشعار.
2. بدّل **العربية/English**: افتح إعدادات النظام ← التطبيقات ← notify_scope_example ← الإشعارات، فيتغير **اسم** القناة ولا تظهر قناة جديدة.
3. بدّل **Loud channel**: تظهر قناة جديدة (`orders_v2`) وتختفي القديمة. وفي سجل الشاشة تظهر `channels ready: {orders: orders_v2}`.
4. اضغط على الإشعار: تفتح صفحة **Order #42**.
5. أغلق التطبيق (اسحبه من قائمة التطبيقات الأخيرة)، لكن **اترك إشعارًا ظاهرًا** من الخطوة 1، ثم اضغط عليه: يفتح التطبيق على **Order #42** (نقر عند الإقلاع البارد).

6. اضغط **Show with image and buttons** واسحب الإشعار للأسفل: تظهر الصورة وزرّان. زر **Track** يفتح **Order #42** ويختفي الإشعار، وزر **Later** يفتح التطبيق دون صفحة الطلب.
7. أعد الخطوة 6، ثم أغلق التطبيق واضغط **Track** من الإشعار: يفتح التطبيق على **Order #42**.
8. اضغط **Cancel all notifications**: تختفي كل الإشعارات.
9. اضغط **Check setup**: يظهر في السجل تقرير بما ينقص الإعداد. (في هذه المرحلة يذكر أن Firebase غير مُعدّ، وهذا طبيعي.)

إن نجحت هذه كلها فالمرحلة 1 سليمة.

---

## 5) المرحلة 2: ربط Firebase

**أ) أدوات لمرة واحدة:**

```bash
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
```

- `flutterfire_cli` **يتطلب Firebase CLI** (السطر الأول)، وإلا سيفشل.
- إن قال لك الطرفية `flutterfire: command not found` فأضف مجلد pub العام إلى PATH: على Linux/macOS `$HOME/.pub-cache/bin`، وعلى Windows `%LOCALAPPDATA%\Pub\Cache\bin`، ثم أعد فتح الطرفية.

**ب) الإعداد (من داخل مجلد `example`):**

```bash
flutterfire configure --platforms=android
```

اختر مشروعًا (أو أنشئ واحدًا) وتأكد أن اسم حزمة Android المعروض هو `com.yourorg.notify_scope_example`. الأمر يكتب `android/app/google-services.json` ويضيف إضافة `com.google.gms.google-services` إلى ملفات Gradle تلقائيًا.

تحقق أن `example/android/app/google-services.json` موجود.

**ج) أعد التشغيل:**

```bash
flutter run -d <معرّف_الجهاز>
```

يجب أن تظهر `Firebase: ready` وقيمة `FCM token` على الشاشة. انسخ التوكن.

> على **المحاكي** لن تحصل على توكن إلا إن كانت صورته تحتوي Google Play.

---

## 6) إرسال رسالة تجريبية

**الطريقة الأولى (رسالة data-only، وهي الأفضل لاختبار الحزمة):**

```bash
curl -X POST "https://fcm.googleapis.com/v1/projects/PROJECT_ID/messages:send" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "Content-Type: application/json" \
  -d '{"message":{"token":"DEVICE_TOKEN","data":{"title":"Order shipped","body":"#42","channel":"orders","route":"order","id":"42"},"android":{"priority":"high"}}}'
```

- `PROJECT_ID`: معرّف مشروع Firebase (إعدادات المشروع في الكونسول).
- `DEVICE_TOKEN`: التوكن المنسوخ من الشاشة.
- يلزمك `gcloud` مسجّلًا بحساب له صلاحية على المشروع (`gcloud auth login`). على PowerShell استخدم `curl.exe` بدل `curl`.

**الطريقة الثانية (للتأكد من وصول FCM فقط):** Firebase Console ← Messaging ← Send test message، والصق التوكن. هذه رسالة *notification* يعرضها النظام على قناة FCM الافتراضية وليس على قناة `orders`.

افحص:

1. **التطبيق مفتوح:** تظهر الرسالة (تعرضها الحزمة محليًا).
2. **التطبيق مغلق** (اسحبه من الأخيرة، ولا تستخدم "إيقاف إجباري" لأنه يوقف FCM): أرسل نفس الأمر، يظهر الإشعار على القناة `orders` (أو `orders_v2` إن بدّلت الصاخب)، والضغط عليه يفتح **Order #42**.
3. **الصورة والأزرار:** أضف داخل `data` في الأمر السابق: `"image":"https://www.gstatic.com/webp/gallery/1.jpg","actions":"[{\"id\":\"track\",\"label\":\"Track\"}]"` وأرسله والتطبيق مغلق.
4. **اختبار المواضيع (اختياري):** غيّر اللغة إلى العربية، انتظر دقيقة، ثم من Firebase Console ← Messaging ← Send test message اختر إرسالًا إلى **موضوع** `lang_ar`: يجب أن تصل الرسالة. ولا تصل رسالة إلى `lang_en` لأن الحزمة ألغت ذلك الاشتراك (تُرسَل الفروق فقط).

---

## 7) أخطاء شائعة وحلولها

| الرسالة أو العَرَض | السبب | الحل |
|---|---|---|
| `requires Flutter SDK >=3.44.0` | Flutter قديم | `flutter upgrade` |
| `Dependency ':flutter_local_notifications' requires core library desugaring to be enabled` | لم تُنفَّذ الخطوة 3 | أضف التعديلين في الخطوة 3 |
| `... compile against version 37 or later of the Android APIs` | حُلّ `flutter_local_notifications` 23 بدل 22 | أبقِ `^22.3.3`، أو اضبط `compileSdk = 37` وثبّت Platform 37 |
| `Failed to find Platform SDK with path: platform;android-36` | منصة 36 غير مثبتة | Android Studio ← SDK Manager ← ثبّت API 36 |
| `Unsupported class file major version` أو أخطاء JDK | JDK قديم | استخدم JDK 17+ (`flutter doctor -v` يعرض المسار) |
| `Android Gradle plugin requires ... Gradle` | Gradle/AGP غير متوافقين | أعد توليد `android` بـ `flutter create` على Flutter 3.44+ |
| `flutterfire: command not found` | PATH ينقصه مجلد pub | الخطوة 5-أ |
| `FlutterFire CLI requires the official Firebase CLI` | Firebase CLI غير مثبت | `npm install -g firebase-tools` ثم `firebase login` |
| الشاشة تقول `Firebase: NOT configured` بعد `flutterfire configure` | `google-services.json` أو إضافة Gradle ناقصة | تحقق من الملف، وأعد `flutterfire configure` ثم `flutter clean` و`flutter run` |
| `no default options were found` | Firebase غير مُعدّ لـ Android | نفس الحل أعلاه |
| لا يظهر توكن | محاكي بلا Google Play، أو لا إنترنت | جرّب جهازًا حقيقيًا |
| لا يظهر أي إشعار | إذن الإشعارات مرفوض، أو القناة مكتومة، أو وضع عدم الإزعاج | زر **Open notification settings** في التطبيق، وزر **Request notification permission** |
| الرسالة لا تصل والتطبيق مغلق | "إيقاف إجباري"، أو توفير بطارية الشركة المصنّعة (Xiaomi وغيرها) | اسحب من الأخيرة فقط، واستثنِ التطبيق من توفير البطارية |
| اسم الحزمة خاطئ بعد `flutter create` | نسيت تغيير `yourorg` | احذف `android` وأعد الأمر (الخطوة 2) |

---

## 8) إن فشل شيء: أرسل لي هذا

1. رقم الخطوة.
2. **نص الخطأ كاملًا** (انسخه من الطرفية، لا لقطة جزئية).
3. ناتج `flutter --version` و`flutter doctor -v`.
4. نظام التشغيل (Windows / macOS / Linux) ونوع الجهاز.
