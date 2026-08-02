# AppIcon — ASSET REQUIRED

This icon set is **empty**. It defines the slot; it does not contain an image.

Audit finding H-1: the repository had no `Assets.xcassets` at all, so the app
built with the blank default icon. This catalog fixes the missing *structure*.
The artwork itself cannot be generated here — it needs a designed
1024x1024 PNG, no alpha channel, no rounded corners (iOS applies the mask).

Drop it in as `AppIcon.png` and add to Contents.json:

    "filename" : "AppIcon.png",

For internal ad-hoc/MDM distribution a missing icon is cosmetic. For App Store
submission it is a hard validation failure before review begins.
