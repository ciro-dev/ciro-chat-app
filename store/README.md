# Store drafts

Texts and answers for the App Store, Google Play and your website. Nothing here is published. You fill in the stores by hand.

| File | What it is for |
|---|---|
| [google-play.md](google-play.md) | All answers for the Play Console |
| [app-store.md](app-store.md) | All answers for App Store Connect |
| [web/](web) | The web pages, in English and Arabic (`web/ar`). Both stores need them. |
| `tool/build_web_pages.py` | Makes the web pages. Do not edit `web/` by hand. |
| `tool/web_pages/` | The texts of the pages, without privacy and terms. Those two come from the app. |

## What to do, in this order

1. **Lawyer.** Give the lawyer the pages in `web/` and the questions below. This takes the longest, so start here.
2. **Company accounts** in both stores.
3. **Fill in your facts.** Open `tool/build_web_pages.py`, replace the texts in `[ ]` at the top, then run `python3 tool/build_web_pages.py`. It lists what is still missing. If the lawyer changes privacy or terms, change them in `assets/translations/en.json` and `ar.json`, run the script and build the app again.
4. **Email.** `support@ciro.app` must work, and somebody must read it every day.
5. **Publish the web pages** at `https://ciro.app`. Copy only the content of `store/web`, for example to `/var/www/ciro-site`. Never copy it into the folder of the backend. The addresses `/u/`, `/reels/` and `/.well-known/` on `ciro.app` must still go to the backend, because links to profiles and reels need them. `deploy/nginx.conf.example` in the backend has only `api.ciro.app` today, so `ciro.app` needs its own part there.
6. **Open every page** on a phone, without a login.
7. **Review login.** Follow "Store review" in `DEPLOYMENT.md` of the backend.
8. **Upload the builds** for internal testing and TestFlight. Test on two real phones.
9. **Record the videos:** five short ones for Google, one of a call for Apple.
10. **Fill in the forms.** First go through every "CHECK:" in the two files.
11. **Send to review.** After the review, close the review login again.

## What waits for the owner

- [ ] Name and address of the company
- [ ] The name in the stores. The drafts use "CiroChat", the name under the icon. The texts in the app say "Ciro".
- [ ] A contact person for child safety, and one for the Apple review
- [ ] Phone number and code of the review login
- [ ] Sell minutes on iPhone in version 1, or later?
- [ ] Who answers reports every day, also on weekends
- [ ] How staff delete an account when somebody asks by email. The web page promises this, but the backend has no tool for it yet. Today only the user can do it, in the app.
- [ ] Icon, feature graphic and screenshots

## What waits for the lawyer

- [ ] Privacy and terms, also for the Saudi personal data law (PDPL). They do not name your company yet.
- [ ] Which authority gets reports of child sexual abuse material, how, and how long you keep the evidence. Write it in `tool/build_web_pages.py` and in `docs/moderation.md` of the backend.
- [ ] Rules in Saudi Arabia for apps with internet calls
- [ ] Contracts about data with LiveKit, Google, Taqnyat, Sightengine and the server host, and sending data outside Saudi Arabia
- [ ] Encryption: see part 6 of [app-store.md](app-store.md)

## Texts of the app that do not fit the code yet

The privacy policy must be true, so correct these before you publish. Change the text, or change the code.

- [ ] **Sightengine.** The policy says that it gets reels, public statuses and reported pictures. The backend sends only reels and their descriptions.
- [ ] **Calls.** The policy says that you store who called whom, when and for how long. I found this list only on the phone, not on the server. The server stores only translated calls.
- [ ] **Last location.** The policy says that you use the location only while it is shared. After the sharing ends, the server keeps the last position until the account is deleted. The code hides it from other people.
