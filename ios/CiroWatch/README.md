# Ciro Watch — تطبيق مصروف الأطفال (Apple Watch)

تطبيق SwiftUI للساعة بيكلّم الباك إند بتاع سيرو مباشرةً بـsession خاصة بالساعة (research R8)،
فالطفل يقدر يشوف فلوسه ويطلب زيادة من غير الآيفون طول ما الساعة عندها نت (FR-073).
كل الأرقام جاية من السيرفر بالهللات (`Int`)، والساعة مش بتحسب أي رقم صرف بنفسها.

## الشاشات

1. **اليوم:** المتاح النهارده (رقم كبير بخانتين عشريتين جوه حلقة)، و"من X النهارده" (الحد الفعلي بعد الزيادات)، ووقت التجديد بتوقيت الجهاز. لو آخر تحديث فشل بيظهر "آخر تحديث …" (FR-074). تحتها حالة آخر طلب (مستني، اتوافق، اتوافق جزئياً، اترفض، انتهى، اتلغى) مع ملاحظة ولي الأمر. الطلب المستني تقدر تلغيه بالضغط عليه.
2. **الشهر:** المتبقي من مصروف الشهر، وكام اتصرف الشهر ده، ورصيد البطاقة.
3. **العمليات:** من زرار القايمة فوق. كل أنواع العمليات اللي في الـcontract، والمرفوضة بسبب الرفض.
4. **طلب زيادة:** من زرار `+` تحت. اختيار سريع 5/10/20/50 ر.س، وبعدين تظبط بالـCrown بخطوة 1 ر.س لحد الحد الأقصى اللي جاي من السيرفر (`limits.maxRequestHalalas`). بعدين السبب، وبعدين إرسال.
   - من غير نت الطلب **مش بيتبعت ومش بيتحفظ** ويظهر "لا يمكن الإرسال بدون اتصال".
   - مسموح وإنت البطاقة موقوفة؛ السيرفر هو اللي بيقرر.
5. **مش مسجّل دخول:** "افتح سيرو على الآيفون" لما الـKeychain فاضي، أو بعد تسجيل الخروج من الآيفون، أو بعد فك الربط (`404 NOT_A_LINKED_CHILD`)، أو لما السيرفر يلغي الـsession.
6. **Complications** بأربع أشكال: circular وrectangular وinline وcorner.
   - بتعرض المتاح النهارده من آخر snapshot، وفيها entry تانية عند `nextDay.startsAt` بأرقام السيرفر لليوم الجديد، فبتعمل reset الساعة 12 بالليل بتوقيت الرياض من غير نت (FR-091).

الدفع نفسه مش من التطبيق، بيكون من Apple Pay بالضغط مرتين على الزرار الجانبي.

## التحديث من غير polling (research R9)

- لما التطبيق يبقى active بيعمل refresh.
- الساعة بتسجّل APNs token بتاعها (`POST /auth/device-token` بـ`platform: "apns-watch"`)، والسيرفر بيبعت **background push** مع كل تغيير. الساعة بتعمل refresh، وبتعمل reload للـcomplication بس لو الأرقام اتغيرت.
- الإشعارات المرئية بتوصل الساعة عن طريق mirroring من الآيفون.
- في `DEBUG` بس، ولو الـpush مش متسجّل، فيه refresh كل 15 ثانية والتطبيق مفتوح. ده مش موجود في Release.

## الملفات وتابعة لأنهي target

| الملف | CiroWatch Watch App | CiroComplication | CiroWatch Watch AppTests |
|---|:---:|:---:|:---:|
| `Shared/*.swift` | ✅ | ✅ | |
| `Resources/*.lproj/Localizable.strings` | ✅ | ✅ | |
| `App/**/*.swift` (ومنها `Auth/`، `Networking/`، `Push/`، `Views/`) | ✅ | | |
| `Complication/CiroComplication.swift` | | ✅ | |
| `Tests/*.swift` | | | ✅ |

## الإضافة لمشروع Flutter (مهمة T181)

> **الحالة (2026-11-19):** الـtargets التلاتة (`CiroWatch Watch App` و`CiroComplication` و`CiroWatch Watch AppTests`) اتعملوا واتربطوا بالملفات حسب الجدول اللي فوق، ومعاهم الـentitlements (`CiroWatch.entitlements`، `Complication/CiroComplication.entitlements`) والـInfo.plist (`WKBackgroundModes`) والـversioning (`Config/Watch.xcconfig`)، وRunner بقى فيه `WatchSessionBridge.swift` و`NotificationActionBridge.swift` ومعتمد على تارجت الساعة. ده اتعمل بمكتبة `xcodeproj` (نفسها اللي CocoaPods بيعدّل بيها المشروع ده)، مش بتعديل نصي للـ`project.pbxproj`.
>
> **تحقق (2026-11-19، بعد تنزيل watchOS 26.5):** بناء الـscheme لـwatchOS Simulator، و`flutter build ios --no-codesign`، وتشغيل 18 اختبار على Apple Watch simulator كلهم نجحوا. التطبيق بيفتح على شاشة "افتح سيرو على الآيفون" بالإنجليزي والعربي (RTL). لو ضفت target جديد للساعة: لازم تضبط `SUPPORTED_PLATFORMS = watchos watchsimulator` عليه بنفسك (إعدادات Flutter على مستوى المشروع بتحط `iphoneos`، وده بيكسر بناء الـRelease)، ولازم مرحلة "Embed Watch Content" في Runner تفضل **قبل** "Thin Binary" وسكريبتات الـPods (غير كده Xcode بيطلّع "Cycle inside Runner").
>
> **اللي لسه:** تحميل منصة watchOS من Xcode (من غيرها مفيش destination للساعة)، وتشغيل الـtests، وتجربة على ساعة حقيقية، وتأكيد الـcapabilities في **Signing & Capabilities** (Push Notifications وApp Groups وBackground Modes → Remote notifications)، وأيقونة التطبيق (`CiroWatch Watch App/Assets.xcassets/AppIcon`).
>
> الخطوات تحت محتفظ بيها كمرجع لو حد احتاج يعمل الـtargets من الأول.

### (مرجع) الخطوات اليدوية الأصلية

الخطوات دي لو اتعملت من واجهة Xcode، مش بتعديل `project.pbxproj` بإيدك (research R19).

1. افتح `ios/Runner.xcworkspace` في Xcode 26.
2. **File → New → Target → watchOS → App**
   - Product Name: `CiroWatch`، واختار **Watch App for Existing iOS App**، والـCompanion هو `Runner`.
   - Interface: SwiftUI. الـBundle ID: `com.ciro.app.chinaparts.watchkitapp`.
   - Deployment Target: **watchOS 10.0**.
   - علّم على **Include Tests** عشان يتعمل target الـtests (`CiroWatch Watch AppTests`)، أو ضيفه بعدين من **File → New → Target → watchOS → Unit Testing Bundle** والـTarget to be Tested هو `CiroWatch Watch App`.
3. امسح `ContentView.swift` وملف الـApp اللي Xcode عمله، وأي ملف test اتعمل لوحده. ضيف الفولدرات `Shared` و`App` و`Resources` (من `ios/CiroWatch/`، **من غير** Copy items) واظبط الـtarget membership زي الجدول. ضيف `Tests/*.swift` للـtest target.
4. **File → New → Target → watchOS → Widget Extension**
   - Name: `CiroComplication`، و**Embed in:** `CiroWatch Watch App`. الـBundle ID: `com.ciro.app.chinaparts.watchkitapp.CiroComplication`.
   - شيل علامة **Include Configuration App Intent**، لأننا بنستخدم `StaticConfiguration`.
   - امسح الملفات اللي اتعملت، وضيف `Complication/CiroComplication.swift` وملفات `Shared` و`Resources`.
5. **Signing & Capabilities**:
   - التارجتين (الساعة والـcomplication): نفس الـTeam بتاع Runner (`TY73VN2JFG`)، و**App Groups** بالقيمة `group.com.cirochat.zooz.chinaparts.watch` (لازم تساوي `SnapshotStore.appGroup`).
   - تارجت الساعة بس: **Push Notifications**، و**Background Modes → Remote notifications**.
   - مفيش Keychain Sharing: الـtokens بتتقري من تطبيق الساعة بس، والـcomplication بتقرا الـsnapshot من الـApp Group.
6. **Versioning:** اعمل xcconfig لكل target من التلاتة فيه `#include "../Flutter/Generated.xcconfig"`، وخلي `MARKETING_VERSION = $(FLUTTER_BUILD_NAME)` و`CURRENT_PROJECT_VERSION = $(FLUTTER_BUILD_NUMBER)`، عشان App Store بيرفض ساعة نسختها مختلفة عن الآيفون.
7. **Runner → Build Phases:** اتأكد إن فيه **Embed Watch Content** وفيه `CiroWatch Watch App.app`.
8. **Project → Info → Localizations:** ضيف Arabic لو مش موجودة. لغة الساعة بتمشي ورا لغة الآيفون.
9. **Build Settings (اختياري):** الكود بيعمل compile سواء الـDefault Actor Isolation كانت `MainActor` (القيمة الافتراضية في Xcode 26) أو `nonisolated`، وفي Swift 5 أو Swift 6.

> الـPodfile مش محتاج يتغير، لأن الساعة مش بتستخدم أي pods.

بعد الخطوات دي لازم الأمرين دول ينجحوا:

```sh
xcodebuild -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" \
  -destination 'generic/platform=watchOS Simulator' build
flutter build ios --no-codesign
```

## تشغيل الـtests

بعد ما الـtest target يتعمل:

```sh
xcodebuild test -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" \
  -destination 'platform=watchOS Simulator,name=Apple Watch Series 10 (46mm)'
```

أو من Xcode: اختار الـscheme بتاع الساعة واضغط ⌘U. الـtests:

- `AllowanceModelsDecodingTests`: الـenvelope، والـnulls، والقيم المجهولة في الـenums، والـerror envelope (`data.pending`)، والـsnapshot، وإسقاط `nextDay`.
- `MoneyFormattingTests`: خانتين عشريتين دايماً بالإنجليزي والعربي.
- `TokenRefresherTests`: refresh واحد في نفس الوقت، والإلغاء بيمسح الـKeychain، والأخطاء المؤقتة بتعيد المحاولة (2 ثانية لحد 60).

## التشغيل على الساعة

1. الساعة لازم تكون paired مع الآيفون اللي هتجرب عليه، والاتنين على نفس الـWi-Fi.
2. فعّل **Developer Mode** على الآيفون وعلى الساعة: Settings → Privacy & Security → Developer Mode.
3. في Xcode اختار الـscheme **CiroWatch Watch App**، والـdestination هو الساعة، واضغط Run.
4. سجّل دخول على الآيفون بحساب طفل مربوط بولي أمر. الآيفون بيبعت للساعة session خاصة بيها عن طريق WatchConnectivity (`ciro/watch_session`). لو الساعة فتحت من غير tokens بتطلبها من الآيفون (`requestTokens`)، ولازم تطبيق سيرو يكون شغال على الآيفون.
5. الـComplication: دوس مطوّل على الـwatch face، وبعدين Edit، واختار "مصروفي" من سيرو.

**لو `flutter run` اشتكى بعد إضافة الـtarget:** شغّل الساعة من Xcode بالـscheme بتاعها، وشغّل Flutter عادي للآيفون.

**APNs:** الـbackground pushes محتاجة `APNS_KEY_ID` و`APNS_TEAM_ID` و`APNS_PRIVATE_KEY` و`APNS_WATCH_TOPIC=com.ciro.app.chinaparts.watchkitapp` و`APNS_ENV` على السيرفر. من غيرهم الساعة بتتحدّث لما تتفتح بس (وفي DEBUG كل 15 ثانية).

## Contracts

- الـAPI: `specs/026-kids-allowance-watch/contracts/rest-api.md` و`watch-connectivity.md` §4.
- تسليم الـsession من الآيفون: `watch-connectivity.md` §2.
- الـpush: `push-notifications.md` (جزء "Watch background push").
