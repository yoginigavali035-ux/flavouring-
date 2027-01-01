# Nutraite

One app, many organizations. Each organization gets its own app on Google Play, with its
own name, logo, splash screen, colours and package, all built from this one codebase.

An organization is a **brand**: a folder in `brands/`. Nothing else has to change to add one.

## Add an organization

```
dart run tool/brand.dart new greenleaf "Green Leaf Clinic" --package com.greenleaf.clinic
```

This creates `brands/greenleaf/`. Then:

1. Put the organization's pictures in that folder.

   | File | Needed? | Used for |
   |---|---|---|
   | `logo.png` | **Yes** (transparent, about 1024 px) | Headers, menus, documents |
   | `logo_full.png` | Optional: logo with the name written out | Login screen |
   | `icon.png` | Optional: square, 1024 px | App icon. Without it: the logo on `iconBackground` |
   | `splash.png` | Optional: square, round artwork, 720 px | Splash. Without it: the logo on a white circle |
   | `login_bg.png` or `.jpg` | Optional | Login background |

2. Edit `brand.json`.

   | Key | Meaning |
   |---|---|
   | `appName` | Name under the icon and inside the app |
   | `shortName` | Start of exported file names, letters and digits only |
   | `applicationId` | Play Store package. **Can never change once uploaded** |
   | `organizations` | Organization names or ids whose accounts may sign in. `*name*` matches part of a name. Empty lets every organization in |
   | `privacyPolicyUrl`, `accountDeletionUrl`, `supportEmail` | Shown in the menu; Play checks them |
   | `colors.primary` | Admin and member screens. Must be dark: white text sits on it |
   | `colors.accent` | Highlights |
   | `colors.staff` | Trainer and reception screens. Must be dark too |
   | `colors.splashCenter`, `splashMid`, `splashEdge`, `iconBackground` | Optional |

   Lighter and darker shades are worked out from these colours.

3. For notifications while the app is closed: in Firebase, add an Android app with this
   package and save its file as `android/app/src/greenleaf/google-services.json`.

## Run and build

```
dart run tool/brand.dart list
dart run tool/brand.dart run greenleaf      # on a phone or emulator
dart run tool/brand.dart apk greenleaf      # APK for testing
dart run tool/brand.dart aab greenleaf      # bundle for Google Play
dart run tool/brand.dart aab all            # every organization
```

Finished files are in `dist/<brand>/`. The editor's Run menu also lists every brand; after
changing a brand's files, run `dart run tool/brand.dart prepare` first.

Plain `flutter build` without a brand is refused, so an app cannot go out with the wrong
organization's branding.

## Google Play

- Each brand is a separate app in Play Console, with its own listing.
- Raise the number after `+` in `pubspec.yaml` before every upload. It is shared by all brands.
- Each brand needs an upload key. Copy `android/key.properties.example` to
  `android/keys/<brand>.properties` and fill it in. Keys are never committed: **back them up**.
- `brands/<brand>/play/app-icon-512.png` is the icon for the listing.
- Play has rules on apps made from one template: each organization should publish from **its
  own developer account**, and near-identical apps in one account risk being rejected as
  spam. Check the current policy before uploading a second brand.

## Where things are

| Path | What |
|---|---|
| `brands/<id>/brand.json` and pictures | The only files edited by hand |
| `brands/<id>/assets`, `play`, `defines.json`; `android/app/src/<id>/res` | Made by the tool |
| `lib/core/brand/brand.dart` | What screens read: `Brand.appName`, `BrandHex.primary` ... |
| `tool/brand.dart` | The tool |

iPhone builds are not set up for brands yet.
