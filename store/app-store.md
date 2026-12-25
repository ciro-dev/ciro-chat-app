# App Store: ready answers

Copy the texts from here into App Store Connect. Checked against the code and Apple's pages on December 25, 2026.

- **CHECK:** means: I could not confirm it. Look at it before you send the form.
- `[LIKE THIS]` means: you fill it in.

These answers are for version 1: chat, calls, statuses, reels, map and translation, on iPhone only. Wallet, kids allowance, Ciro Fuel and the Watch app are hidden or left out.

## 1. App information

| Field | Answer |
|---|---|
| Bundle ID | `com.cirochat.zooz.chinaparts`. You cannot change it after the first upload. |
| Primary category | Social Networking |
| Secondary category | Photo & Video |
| Price | Free |
| Privacy policy | `https://ciro.app/privacy.html`, for Arabic `https://ciro.app/ar/privacy.html` |
| Support URL | `https://ciro.app/support.html`, for Arabic `https://ciro.app/ar/support.html` |
| Copyright | `2026 [COMPANY NAME]` |
| Content rights | Users post their own content, and the terms allow you to show it. **CHECK:** ask the lawyer how to answer the question about content of others. |
| Licence agreement | Apple's standard one. The app also shows your own terms at the login. |

**Name** (at most 30 characters), the same in both languages. **CHECK:** only App Store Connect can tell you if the name is still free.

```text name 30
CiroChat
```

**Subtitle, English and Arabic** (at most 30 characters each):

```text subtitle-en 30
Chat, calls and translation
```

```text subtitle-ar 30
محادثات ومكالمات وترجمة
```

**Keywords.** Apple allows 100 **bytes**, and an Arabic letter counts as 2. ([Apple's page](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/))

```text keywords-en 100b
messenger,video,voice,group,reels,status,friends,map,stories,interpreter,arabic,social,talk
```

```text keywords-ar 100b
ماسنجر,فيديو,صوت,أصدقاء,ريلز,خريطة,مترجم,مجموعات
```

**Promotional text, English and Arabic** (at most 170 each). You can change it without a review.

```text promo-en 170
Call somebody who speaks another language and read the translation while you talk. Or put the phone between you and let “Talk and translate” speak for you both.
```

```text promo-ar 170
اتصل بشخص يتحدث لغة أخرى واقرأ الترجمة أثناء الحديث. أو ضع الهاتف بينكما ودع «تحدث وترجم» يتكلم بلغة كل منكما.
```

**Description.** Use the full descriptions from [google-play.md](google-play.md), part 1. The limit is also 4000 characters. If you sell minutes in this version, add this line after "60 minutes of translation":

```text minutes-en 0
• You can buy more minutes in the app
```

```text minutes-ar 0
• يمكنك شراء المزيد من الدقائق داخل التطبيق
```

**Screenshots** ([sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)): 1 to 10 for an iPhone with Dynamic Island, for example 1206 × 2622 or 1179 × 2556, without transparency. You need none for iPad, because the app is for iPhone only. Show the same screens as on Google Play. Do not show an Android phone.

## 2. Countries

- **Saudi Arabia first.** The server sends login codes only to `+966` numbers, until you change `SMS_COUNTRY_CODES`.
- **Not mainland China.** The app uses CallKit, Apple's call screen. Apple has refused such apps in China ([report from 2018](https://9to5mac.com/2018/05/19/apple-cracking-down-on-callkit-apps-in-china-app-store-due-to-government-regulation/)).
- **Not France,** until you have the French paper about encryption. See part 6.
- **CHECK:** App Store Connect may ask about your trader status for the European Union, also when you do not sell there. Answer it truthfully.

## 3. Privacy labels

**Do you collect data?** Yes.
**Do you use data to track people?** No, for every type. The app has no ads and sells no data.

[Apple's page about the types](https://developer.apple.com/app-store/app-privacy-details/)

| Apple's type | Linked to the person | Purpose | What it is |
|---|---|---|---|
| Name | Yes | App Functionality | Profile |
| Email Address | Yes | App Functionality | Profile, optional |
| Phone Number | Yes | App Functionality | Login |
| Precise Location | Yes | App Functionality | Map and location in a chat, only when the user shares it |
| Coarse Location | Yes | App Functionality | Rough area of a status on the map |
| Contacts | Yes | App Functionality | Phone numbers from the phone book, only after "Continue" |
| Emails or Text Messages | Yes | App Functionality | Chats |
| Photos or Videos | Yes | App Functionality | Chats, statuses, reels, profile photo |
| Audio Data | Yes | App Functionality | Voice notes, voice statuses, translation |
| Other User Content | Yes | App Functionality | Text about you, comments, files, reports |
| User ID | Yes | App Functionality | Ciro ID, account number |
| Device ID | Yes | App Functionality, Analytics | Address of the phone for notifications. The Google code in the app also uses a number for each installation. |
| Purchase History | Yes | App Functionality | Bought minutes. Leave it out if you do not sell minutes in this version. |
| Product Interaction | Yes | App Functionality | Seen reels, likes, follows, used minutes |
| Other Diagnostic Data | No | Analytics, App Functionality | Firebase and Google's ML Kit |
| Other Data Types | No | Analytics, App Functionality | Firebase and Google's ML Kit: type of phone, system version |

**CHECK:**

- **Google Maps.** Google says that its privacy file lists what the map code collects. I found no such file in the project. After the archive, open Xcode > Organizer > **Generate Privacy Report** and compare it with this table. Add what is missing, for example Crash Data.
- **ML Kit** is only in the app for Ciro Fuel, which is hidden. The last two rows stay, because Firebase needs them too.

**Do not tick:** Health, Fitness, Payment Info (Apple takes the payment), Credit Info, Sensitive Info, Browsing History, Search History, Advertising Data.

**Who receives data** (the same list as in the privacy policy, in case Apple asks): LiveKit (calls), Google (translation, maps, fonts, notifications), Apple (notifications, purchases), Taqnyat (phone number for the SMS), Sightengine (check of reels), the server host.

## 4. Age rating

Fill in the questions, then raise the result to 18+. Apple writes that you [must raise it when your own terms ask for a higher age](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/). Your terms say 18.

| Question ([meaning](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)) | Answer |
|---|---|
| Parental controls | No |
| Age assurance | No. The app only asks people to confirm that they are 18. It does not check it. |
| Unrestricted web access | No. Links open in the browser of the phone. |
| User-generated content | Yes |
| Messaging and chat | Yes |
| Social media | Yes: a reels feed with likes, comments and followers |
| Social media disabled for users under 13 | No |
| Advertising | No |
| Shared location | Yes. This question is [new since November 16, 2026](https://developer.apple.com/news/?id=yxkh08us). |
| Dating and relationships | No. This question is new too. |
| Bad language, suggestive themes | Infrequent. Users can post it before somebody reports it. |
| Sexual content or nudity | None. The terms forbid it, and reels are checked first. |
| Violence, horror, weapons | None |
| Alcohol, tobacco, drugs | None |
| Medical, wellness | None |
| Gambling, contests, loot boxes | None / No |
| Made for Kids | No |
| **Override to Higher Age Rating** | **18+** |
| Age suitability URL | Leave it empty |

**CHECK:** the exact words in the form can be different. Choose the answer with the same meaning.

## 5. Review information

| Field | Answer |
|---|---|
| Sign-in required | Yes |
| User name | `[REVIEW PHONE NUMBER, with +966]` |
| Password | `[REVIEW LOGIN CODE, 6 digits]` |
| Contact | `[FIRST NAME, LAST NAME, PHONE, EMAIL OF YOUR CONTACT PERSON]` |
| Attachment | The short video of a call between two phones (see below) |

First do the steps in `DEPLOYMENT.md`, part "Store review", in the backend project. Log in once with the account, make one chat with a second account of the company, and post a status and a reel.

**Notes** (at most 4000 bytes):

```text notes 4000b
CiroChat is a chat and calling app with statuses, short videos (reels), a map of friends and translation in calls. It is for people aged 18 and over. iPhone only.

LOGIN
The login uses a phone number and a code by SMS. For the number given here no SMS is sent. The code is always the one in the password field.
1. The country Saudi Arabia (+966) is already chosen. Enter the number without +966 and tap "Send Code".
2. Enter the code and tap "Verify".
3. On "Profile Info", tap "Save info".
4. "Find your friends" explains the use of contacts. Tap "Continue". You can refuse the question of iOS. The app still works.

CALLS (background mode: Voice over IP)
Open a chat and tap the phone or video icon. An incoming call rings with CallKit, also when the app is closed. The attached video shows this between two iPhones. We use VoIP pushes only for calls.

OTHER BACKGROUND MODES
Audio: a running call or a voice note continues in the background.
Location: only while the user shares their location on the map. It starts on the Map tab with "Share My Location" and ends with Ghost Mode. We ask only for "While Using the App".

USER CONTENT (guideline 1.2)
- Terms with zero tolerance for abusive content: shown before the login, and in You > Help & Feedback.
- Filter: every reel is checked automatically before others can see it.
- Report: in a chat, tap the three dots, then "Report". Press and hold a message to report it. Statuses, comments, reels and people on the map have the same menu.
- Block: in the same menus. Blocked people: You > Privacy > Blocked people.
- We review reports within 24 hours, remove the content and close accounts.
- Contact: support@ciro.app, also in You > Help & Feedback.

ACCOUNT DELETION (guideline 5.1.1)
You > Delete account. The code for this account is the same as for the login. Please do this test last. You can log in again with the same number and get a new, empty account.

TRANSLATION (guideline 5.1.2)
In a call, tap More, then Translate. Or tap the translate icon at the top of Chats for "Talk and translate". Before the first use the app says that the voice is sent to Google, and asks for permission. Calls are not recorded.
```

Add this part only if you sell minutes in this version:

```text notes-iap 0
IN-APP PURCHASE
Translation minutes are consumable. You > Translation minutes > choose a package. They are used up while a call or "Talk and translate" is translated. Every new account starts with 60 minutes.
```

**CHECK before you send these notes.** The notes must describe the build that you upload:

- [ ] A closed iPhone rings. On December 25, 2026 the app part of this was not finished yet.
- [ ] The app asks for permission before the first translation and names Google.
- [ ] The app asks only for "While Using the App" for the location.
- [ ] The build has no background mode except the ones in the notes. `remote-notification` for normal notifications is fine.
- [ ] The code for "Delete account" works with the review number. I read it in the code, but did not try it on a phone.

**The video** (about one minute, two iPhones side by side): show that the app is closed on phone B. Call from phone A. Phone B rings on the lock screen. Answer and talk. Tap **More > Translate** and show the text. End the call. Use invented names.

## 6. Encryption (export compliance)

The facts, for you and the lawyer:

- The app uses only standard encryption: TLS for the connection to the server, and the encryption of WebRTC (DTLS and SRTP) for calls. It has no encryption of its own.
- The calls bring their own encryption code (WebRTC). It does not come from iOS.
- Chats are not end-to-end encrypted.

| Question | Answer that fits these facts |
|---|---|
| Does the app use encryption? | Yes |
| Which kind? | Standard encryption, instead of or in addition to the one in Apple's system |
| Is the app available in France? | No |

With these answers [Apple's table](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption) asks for no document. For France you would need a French declaration first.

**You decide, with the lawyer:**

- [ ] Whether the American export rules ask you for a yearly report about the app. Apple says that [you are responsible for this](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance). **CHECK:** I could not confirm this from an official page.
- [ ] Whether you put the answer into the app (`ITSAppUsesNonExemptEncryption` in `Info.plist`). It is not there today, so App Store Connect asks at every upload. That is fine for version 1.
- [ ] Whether Saudi Arabia has its own rules for apps with calls and encryption.

## 7. Purchases (translation minutes)

You can also publish version 1 without them. Then leave `PAYMENT_PROVIDER_TRANSLATION_MINUTES_IOS` empty, and the app shows no shop.

To sell minutes:

1. Accept the **Paid Apps Agreement**, and fill in the bank and tax forms. Only the account holder can do this.
2. Make one product for each package. Type: **Consumable**. Product ID: `[PRODUCT ID]`, for example `translation_minutes_60`. Add a name and a description in English and Arabic, a price and a screenshot of the shop.
3. Go to **App Information > App Store Server Notifications**. Enter this address for **Production** and for **Sandbox**, and choose **Version 2** ([Apple's steps](https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/enter-server-urls-for-app-store-server-notifications)):

   ```text webhook 0
   https://api.ciro.app/payments/webhook/apple
   ```
4. On the server, set `APPLE_BUNDLE_ID`, `APPLE_APP_APPLE_ID` (the number in App Information) and `PAYMENT_PROVIDER_TRANSLATION_MINUTES_IOS=apple`. Enter each product ID at its package (`appleProductId`). You can set it only once.
5. Test with a sandbox account on a real iPhone.
6. Send the products to review **together with** the app version.

The account of the reviewer may buy with Apple's test money. You need no extra setting for this.
