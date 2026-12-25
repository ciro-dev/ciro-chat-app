# Google Play: ready answers

Copy the texts from here into the Play Console. Checked against the code and Google's pages on December 25, 2026.

- **CHECK:** means: I could not confirm it. Look at it before you send the form.
- `[LIKE THIS]` means: you fill it in.
- Google can change the words of a question. Then choose the answer with the same meaning.

These answers are for version 1: chat, calls, statuses, reels, map and translation. Wallet, kids allowance and Ciro Fuel are hidden. If you show one of them later, change the forms first.

## 1. Store listing

| Field | Answer |
|---|---|
| App or game | App |
| Category | Social |
| Free or paid | Free |
| Email | `support@ciro.app` |
| Website | `https://ciro.app` |
| Countries | Saudi Arabia only. The server sends login codes only to `+966` numbers, until you change `SMS_COUNTRY_CODES`. |

**Name** (at most 30 characters), the same in both languages:

```text name 30
CiroChat
```

If you choose another name, change `app` in `tool/build_web_pages.py` too. Google wants the same name on the web pages.

**Short description, English** (at most 80):

```text short-en 80
Chat, call, watch reels and see your friends on the map. Calls with translation.
```

**Short description, Arabic** (at most 80):

```text short-ar 80
دردش واتصل وشاهد الريلز واعرف أين أصدقاؤك على الخريطة. مكالمات مع ترجمة.
```

**Full description, English** (at most 4000):

```text full-en 4000
CiroChat brings your chats, calls, reels and statuses together in one app.

CHAT
• Write to one person or to a group
• Send photos, videos, voice notes, files, contacts and your location
• Delete a message for yourself or for everyone

CALL
• Voice and video calls, with one person or a group
• Share your screen in a call

UNDERSTAND EACH OTHER
• Turn on translation in a call and read what the other person says in your language
• In a call with one person, you can also hear the translation
• Talk and translate: hold the button and speak, and the person next to you hears it in their language
• 13 languages, among them Arabic, English, French, Hindi, Turkish and Chinese
• A new account starts with 60 minutes of translation

SHARE
• Statuses with text, photo, video or voice, for 24 hours
• Reels: record or choose a short video, follow people, like and comment
• A map that shows friends who share their location with you

YOU DECIDE
• Choose who sees your photo, your statuses and when you were last online
• Ghost mode hides you from the map
• Block and report people, messages, statuses, reels, comments and groups
• Delete your account in the app at any time

CiroChat is for people who are at least 18 years old. Translation is done by a computer and can be wrong. CiroChat cannot call emergency numbers.

Questions? support@ciro.app
```

**Full description, Arabic** (at most 4000):

```text full-ar 4000
يجمع CiroChat محادثاتك ومكالماتك ومقاطع الريلز والحالات في تطبيق واحد.

الدردشة
• راسل شخصًا واحدًا أو مجموعة
• أرسل الصور والفيديوهات والرسائل الصوتية والملفات وجهات الاتصال وموقعك
• احذف الرسالة لديك فقط أو لدى الجميع

المكالمات
• مكالمات صوت وفيديو مع شخص واحد أو مع مجموعة
• شارك شاشتك أثناء المكالمة

افهموا بعضكم
• فعّل الترجمة أثناء المكالمة واقرأ بلغتك ما يقوله الشخص الآخر
• وفي المكالمة مع شخص واحد، يمكنك أيضًا سماع الترجمة
• تحدث وترجم: اضغط الزر مطولًا وتحدث، فيسمع من بجانبك كلامك بلغته
• 13 لغة، منها العربية والإنجليزية والفرنسية والهندية والتركية والصينية
• يبدأ الحساب الجديد بـ 60 دقيقة ترجمة

شارك
• حالات بالنص أو الصورة أو الفيديو أو الصوت لمدة 24 ساعة
• ريلز: سجّل فيديو قصيرًا أو اختره، وتابع الآخرين وأعجب بمقاطعهم وعلّق عليها
• خريطة تعرض أصدقاءك الذين يشاركونك موقعهم

القرار لك
• اختر من يرى صورتك وحالاتك ووقت آخر ظهور لك
• وضع التخفي يخفيك عن الخريطة
• احظر الأشخاص، وأبلغ عن الأشخاص والرسائل والحالات والريلز والتعليقات والمجموعات
• احذف حسابك من داخل التطبيق في أي وقت

تطبيق CiroChat مخصص لمن لا يقل عمرهم عن 18 عامًا. تتم الترجمة آليًا وقد تكون غير صحيحة. لا يمكن لتطبيق CiroChat الاتصال بأرقام الطوارئ.

للأسئلة: support@ciro.app
```

**Pictures** ([sizes](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)):

| Picture | Size |
|---|---|
| Icon | 512 × 512, PNG, at most 1 MB |
| Feature graphic | 1024 × 500, JPEG or PNG without transparency |
| Phone screenshots | 2 to 8. Best: at least 4 of 1080 × 1920. One set in English, one in Arabic. |

Show chats, a call with translation, reels, a status and the map. Use invented names and your own pictures. Show no real phone number and no wallet.

## 2. Privacy policy, ads and other short forms

All of these are under **Policy and programs > App content**.

| Form | Answer | Why |
|---|---|---|
| Privacy policy | `https://ciro.app/privacy.html` | The same text as in the app |
| Ads | No, my app does not contain ads | No ad code in the app |
| Advertising ID | No | No ad or analytics code. **CHECK:** upload the bundle first. The console says if the permission `AD_ID` is in it. |
| Government app | No | |
| News app | No | |
| Health | My app has no health features | |
| Financial features | [My app doesn't provide any financial features](https://support.google.com/googleplay/android-developer/answer/13849271?hl=en) | Wallet, allowance and Ciro Fuel are hidden, and in production the server answers 404. Every app must send this form, also with this answer. |

On Android, version 1 sells nothing. Leave `PAYMENT_PROVIDER_TRANSLATION_MINUTES` and the setting with `_ANDROID` empty on the server. Google wants its own payment system for digital goods.

## 3. App access (login for the reviewer)

Choose: **All or some functionality is restricted.** Google wants a login that [works at any time and from any country, with instructions in English](https://support.google.com/googleplay/android-developer/answer/15748846?hl=en).

First do the steps in `DEPLOYMENT.md`, part "Store review", in the backend project. The login works only while both settings are on the server.

| Field | Answer |
|---|---|
| Name | Review account |
| Username | `[REVIEW PHONE NUMBER, with +966]` |
| Password | `[REVIEW LOGIN CODE, 6 digits]` |

```text access-en 0
The app uses a phone number and a code sent by SMS. For this number no SMS is sent. The code is always the one given here.
1. Open the app. The country Saudi Arabia (+966) is already chosen.
2. Enter the phone number without +966 and tap "Send Code".
3. Enter the 6-digit code and tap "Verify".
4. On "Profile Info", tap "Save info".
5. On "Find your friends", tap "Not now" or "Continue". Both work.
All features are open after the login. No payment is needed.
To test a chat or a call, open the chat that is already in the list.
```

Before the review, log in with this account and make one chat with a second account of the company. Write in the chat, so that the reviewer finds something. Add a status and a reel.

## 4. Target age and content rating

**Target audience and content:** choose only **18 and over**. Then turn on **Restrict Minor Access** on the same screen. People that Google knows to be under 18 then cannot find or install the app. This fits the terms, which say 18. ([Google's page](https://support.google.com/googleplay/android-developer/answer/9867159?hl=en))

**Content rating:** email `support@ciro.app`, category **Social or communication**. **CHECK:** the questions are only visible in the console. These answers fit the app:

| Question about | Answer |
|---|---|
| Can people talk to each other or exchange content? | Yes: messages, calls, statuses, reels, comments |
| Can they share content with people they do not know? | Yes: reels are public |
| Does the app show the user's location to others? | Yes, only if the user turns it on |
| Can people block and report? | Yes, both |
| Is content checked? | Yes. Every reel is checked automatically before others see it. Staff review reports within 24 hours. |
| Can people buy digital goods? | No on Android |
| Violence, sexual content, drugs, gambling, bad language **made by you** | No. The terms forbid them for users too. |
| Is it a web browser or a search engine? | No |

## 5. Data safety

First the general questions:

| Question | Answer |
|---|---|
| Does the app collect or share required user data types? | Yes |
| Is all data encrypted in transit? | Yes. The app talks to the server with `https` and `wss`. `tool/build_release.sh` stops a build without them. |
| How do people create an account? | Phone number and a code by SMS. **CHECK:** the closest choice is "Username and other authentication". |
| Link to delete the account | `https://ciro.app/delete-account.html` |
| Can people delete some data without deleting the account? | Yes. The same link explains how. |
| Independent security review | No |
| Families policy | Does not apply |

**Why "Shared" is "No" everywhere:** Google does not count companies that [only work for you and follow your instructions](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en), and it does not count what a user sends to another user. For you these companies are LiveKit, Google Cloud, Taqnyat, Sightengine and the server host. **CHECK:** the lawyer confirms that you have a data processing agreement with each of them. If one is missing, answer "Yes" for the data that this company gets.

Tick exactly these types. "Processed ephemerally" is **No** for all of them.

| Data type | Collected | Shared | User can refuse? | Purpose | Where in the app |
|---|---|---|---|---|---|
| Approximate location | Yes | No | Optional | App functionality | Map, status on the map |
| Precise location | Yes | No | Optional | App functionality | Map, location in a chat |
| Name | Yes | No | Required | App functionality, Account management | Profile |
| Email address | Yes | No | Optional | Account management | Profile |
| User IDs | Yes | No | Required | App functionality, Account management | Ciro ID, account number |
| Phone number | Yes | No | Required | App functionality, Account management, Fraud prevention and security | Login |
| Other in-app messages | Yes | No | Required | App functionality | Chats |
| Photos | Yes | No | Optional | App functionality | Chat, status, profile photo |
| Videos | Yes | No | Optional | App functionality | Chat, status, reels |
| Voice or sound recordings | Yes | No | Optional | App functionality | Voice notes, voice status, translation |
| Other audio files | Yes | No | Optional | App functionality | Audio file in a chat |
| Files and docs | Yes | No | Optional | App functionality | Document in a chat |
| Contacts | Yes | No | Optional | App functionality | Phone numbers from the phone book, only after "Continue" |
| App interactions | Yes | No | Required | App functionality | Seen reels, likes, follows, used translation minutes |
| Other user-generated content | Yes | No | Optional | App functionality | Text about you, statuses, reels, comments, reports |
| Crash logs | Yes | No | Required | Analytics | Only from the [Google Maps code](https://developers.google.com/maps/documentation/android-sdk/play-data-disclosure) in the app |
| Diagnostics | Yes | No | Required | Analytics | Google Maps, [Firebase](https://firebase.google.com/docs/android/play-data-disclosure) and the [QR scanner](https://developers.google.com/ml-kit/android-data-disclosure) |
| Device or other IDs | Yes | No | Required | App functionality, Analytics | Address of the phone for notifications, Firebase and Google Maps numbers |

Do **not** tick these. The app does not collect them on Android:

- Address, race, beliefs, sexual orientation, other personal info
- Card or bank data, purchase history, credit score
- Health, fitness, calendar, emails, SMS, installed apps, web history
- Music files
- In-app search history. The server answers a search and does not save it.

If you add Crashlytics or sell minutes on Android later, change this form first.

## 6. Permissions

Google shows a form for each of these after you upload the bundle.

**CHECK first:** the permission list of the bundle (Play Console > App bundle explorer) must **not** have `ACCESS_BACKGROUND_LOCATION`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `SYSTEM_ALERT_WINDOW` or `NFC`. The answers below are only true without them.

### Contacts

From January 27, 2027, Google asks for a reason if an app [targets Android 17 and reads the phone book](https://support.google.com/googleplay/android-developer/answer/16935362?hl=en). This app targets Android 16 today. **CHECK:** if the console already shows the form, choose finding friends on the server ("server-side friend matching") and write:

```text contacts 0
CiroChat is a messaging and calling app. People find each other by phone number. After a clear in-app explanation and only after the user taps "Continue", the app sends the phone numbers (no names) of the contacts to our server to show which contacts already use CiroChat, and repeats this when the app opens so that new friends appear. The Android contact picker is not enough: it returns only contacts that the user picks one by one, so it cannot show who already uses the app or keep the list current. The user can refuse and still use the app, and can turn it off in You > Privacy. The numbers are then deleted from our server.
```

### Precise location

There is a [similar new form](https://support.google.com/googleplay/android-developer/answer/18100766?hl=en) for precise location. **CHECK:** fill it in if the console shows it.

```text location 0
Precise location is used only while the user shares their location on the map, sends a location in a chat, or posts a status on the map. Friends who have each other's number use it to find and meet each other, so a rough area is not enough. Sharing is live and continues while it is on, so a one-time location button is not enough. The app does not ask for background location. Sharing always starts on the screen, with a notification that stays visible.
```

### Full-screen notification (`USE_FULL_SCREEN_INTENT`)

[Google allows this for calling and alarm apps](https://support.google.com/googleplay/android-developer/answer/13392821?hl=en). Choose **making and receiving calls**, and say yes to the automatic permission.

```text fullscreen 0
CiroChat is a calling app. When somebody calls, the app shows the incoming call over the lock screen, with buttons to answer and decline. It is used for incoming calls only.
```

### Foreground services

Each type needs a text and a link to a short video. Put the videos on YouTube as "unlisted".

How to record: a real phone, the app in English, 20 to 40 seconds, no private names or numbers. Start every video on the home screen of the phone. Show the notification at the end. A second person holds the second phone.

**CHECK:** record the videos with the build that you upload. The names of the permissions must be the same as in the list in the console.

| Type | Choose in the form |
|---|---|
| Microphone | Background audio access |
| Camera | Background camera streaming |
| Media projection | Projection and streaming of the screen |
| Location | Background location updates: user-initiated location sharing |
| Phone call | Calling (VoIP) |

**Microphone**

```text fgs-mic 0
During a voice or video call that the user started or answered, the microphone must stay on when the user locks the phone or opens another app. Without the service, the other person would suddenly hear nothing. It stops when the call ends. A notification is visible all the time.
```

Video: open a chat, tap the phone icon, the other person answers. Go to the home screen and keep talking. Pull down the notifications and show the call. Go back and end the call. The notification is gone.

**Camera**

```text fgs-camera 0
During a video call that the user started or answered, the other person must still see the user when the user opens another app for a moment. Without the service, Android stops the camera and the picture freezes. It is never used outside of a call. It stops when the call ends or the user turns the camera off.
```

Video: open a chat, tap the video icon, the other person answers. Show both pictures. Go to the home screen, show the notification, go back to the call. Turn the camera off, then end the call.

**Media projection (screen sharing)**

```text fgs-projection 0
In a call, the user can share the screen with the other people in the call. The user taps "Share Screen" and confirms the question of Android each time. The service keeps the sharing alive while the user shows another app. It stops when the user taps "Stop Sharing" or ends the call. The screen is not saved.
```

Video: start a video call, tap **More**, then **Share Screen**. Accept the question of Android. Open another app and show that the second phone sees it. Go back, tap **More**, then **Stop Sharing**.

**Location**

```text fgs-location 0
On the map, the user can tap "Share My Location" to show friends where they are. Sharing is live, so it must continue when the user opens another app. Otherwise friends would see an old position. A notification says that the location is shared. It stops when the user turns on Ghost Mode.
```

Video: open **Map**, tap **Share My Location**, allow the location. Show your own picture on the map. Go to the home screen and show the notification. Go back, turn on Ghost Mode. The notification is gone.

**CHECK:** test on a phone that Ghost Mode really ends the sharing and removes the notification.

**Phone call**

```text fgs-call 0
CiroChat makes and receives internet calls. The service shows the incoming or running call as a call notification and keeps it alive while the user does something else. If it stopped, the call would end or the phone would not ring. It stops when the call ends.
```

Video: close the app completely. The second phone calls. The phone rings and shows the call screen. Answer, talk, go to the home screen, show the call notification, end the call.

## 7. Child safety form

Google asks for this in the category Social. ([Policy](https://support.google.com/googleplay/android-developer/answer/14585136?hl=en), [help page](https://support.google.com/googleplay/android-developer/answer/14747720?hl=en))

| Google wants | Answer |
|---|---|
| Public rules against child sexual abuse and exploitation | `https://ciro.app/child-safety.html`. The page names the app and the rules. |
| A way to report inside the app | Yes. Report is in chats, messages, groups, statuses, reels, comments and on the map, with the reason "Harms or endangers a child". |
| You act when you learn of such material | Yes. Staff ban the person and remove the content. See `docs/moderation.md` in the backend project. |
| You follow the child safety laws and report to the authority | Yes, **only after** the lawyer named the authority and you wrote it in `tool/build_web_pages.py` and in `docs/moderation.md` |
| Contact person | `[NAME OF A PERSON IN YOUR COMPANY]`, `support@ciro.app`. This person must be able to explain how you handle such reports. Google writes to this address, so somebody must read it every day. |
