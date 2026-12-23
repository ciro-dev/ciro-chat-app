# App links on `ciro.app`: handoff to the backend team

Profile links (the user's QR code) and reel links move to **`https://ciro.app`**. The Flutter app is ready. It needs the changes below before links work.

The app's QR scanner accepts only `https://ciro.app/u/<ciroId>/<code>`. It rejects a `profileLink` on any other domain, including `cirochat.com`.

Backend code referred to here: branch `feat/027-ciro-fuel`, commit `48d8b7e`.

## What to do

| # | Task | Without it |
|---|---|---|
| 1 | Point `ciro.app` at the backend server, with HTTPS | No link opens, in the app or in a browser |
| 2 | Build `profileLink` on `https://ciro.app` | The app rejects every user's QR code |
| 3 | Add `/reels/*` to the Apple file | Reel links open the browser on iPhone |
| 4 | Set the Android fingerprint | All links open the browser on Android |
| 5 | Merge and deploy the branch | None of the above is live |

Tasks 1, 2 and 5 must be live before the new app version is released.

## 1. Domain and HTTPS

Status on 24 December 2026:

- `ciro.app` does not resolve (`SERVFAIL`). The registry delegates it to `ns-cloud-c1` to `ns-cloud-c4.googledomains.com`, and `ns-cloud-c1` refuses queries for it. The DNS zone is probably missing there.
- The server behind `cirochat.com` (`72.60.35.220`) has no site for `ciro.app`. It answers that name with the `admin.chinaparts.com` certificate, so a DNS record alone is not enough.

Needed:

- An `A` record for `ciro.app` that points to the backend server.
- A certificate for `ciro.app`. Browsers open `.app` domains over HTTPS only.
- An nginx server block that forwards these paths to the backend:
  - `/u/`
  - `/reels/`
  - `/.well-known/apple-app-site-association`
  - `/.well-known/assetlinks.json`

Serve the two `.well-known` files with status `200` and no redirect, not even to `www`. Apple and Google do not follow redirects for them.

The API does not move. The app keeps calling the current API domain.

## 2. `profileLink` on `ciro.app`

In `src/modules/app-links/app-links.util.ts`:

```ts
const DEFAULT_BASE_URL = 'https://ciro.app';
```

Please change the default, not only the environment variable. `deploy.yml` rewrites `.env` on every deploy and does not write `APP_LINK_BASE_URL`, so with that workflow a value added by hand on the server is lost at the next deploy.

Also update:

- `APP_LINK_BASE_URL` in `.env.example`, and in the `.env` of every server that sets it. Test servers need `https://ciro.app` too.
- The test `uses cirochat.com by default` in `app-links.controller.spec.ts`.

The response shape does not change:

```json
{ "ciroId": "ahmed_m", "profileLink": "https://ciro.app/u/ahmed_m/3f9a2b7c1d" }
```

## 3. Reel links on iPhone

The app now shares reels as `https://ciro.app/reels/<reelId>`. The Apple file lists only `/u/*`. In `appleAppSiteAssociation()`:

```ts
components: [{ '/': '/u/*' }, { '/': '/reels/*' }],
```

Update the test `serves the Apple file as plain JSON for /u/ links only` to match.

`GET /reels/:id` already serves the web page, so it needs no change.

## 4. Android fingerprint

There is no release signing key yet: release builds are signed with a developer's debug key. For testing, set:

```
ANDROID_CERT_SHA256=99:51:3A:FA:18:BC:67:33:B8:C6:2C:6E:A0:4A:72:89:45:33:AD:36:D4:0A:2C:DC:CE:9C:55:F0:19:9E:20:34
```

This is the debug key of one development machine. Builds from another machine need their own fingerprint. The variable accepts several, separated by commas.

Before the store release we will send:

- The fingerprint of the release certificate. Replace the debug one with it.
- The final package name. The current one, `com.example.ciro_chat_app`, is not accepted by Google Play. `deploy.yml` does not write `ANDROID_PACKAGE_NAME` either, so change `DEFAULT_ANDROID_PACKAGE_NAME` or add the variable there.

## 5. Deploy

`main` does not contain the app-links module yet, and `deploy.yml` deploys from `main`. On `https://cirochat.com`, `/users/me`, `/u/…` and both `.well-known` files return `404` today.

The app also needs the rest of the profile API from the same branch, so please deploy the backend before we release the app. The app reads `ciroId` and no longer reads `username`.

## How to check

```bash
# 200, application/json, no redirect. Must list /u/* and /reels/*
curl -i https://ciro.app/.well-known/apple-app-site-association

# 200, application/json, no redirect. Must not be []
curl -i https://ciro.app/.well-known/assetlinks.json

# 200, text/html
curl -i https://ciro.app/u/ahmed_m/3f9a2b7c1d
curl -i https://ciro.app/reels/000000000000000000000000

# Must start with https://ciro.app/u/
curl -s https://<api-host>/users/me -H "Authorization: Bearer <token>" | jq -r .data.profileLink
```

What Apple and Google see:

- `https://app-site-association.cdn-apple.com/a/v1/ciro.app`
- `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://ciro.app&relation=delegate_permission/common.handle_all_urls`

Phones read these files when the app is installed. After changing one, reinstall the app before testing. Apple also caches its copy, so a change can take time to appear there.

## At the store release

`/reels/:id` sends a phone without the app to a store page. The defaults in `reels-redirect.controller.ts` are placeholders. Set `REELS_IOS_STORE_URL` and `REELS_ANDROID_STORE_URL` once the app is published, and add both to `deploy.yml`.

## What we need back

1. Confirmation that tasks 1, 2 and 5 are live, so we can release the app.
2. A real `profileLink` and a test account on that server, for the end-to-end test on a phone.
