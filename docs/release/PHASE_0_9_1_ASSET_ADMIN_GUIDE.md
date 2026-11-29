# Administrator guide — Detective case images

How to add, replace and remove the images that appear in Detective Mode.
You need an account with the **`story.manage`** permission (ADMIN, CONTENT_EDITOR or SUPER_ADMIN). If the
Studio refuses an upload, the account is missing that permission — ask a super admin.

## What you can upload

| | |
|---|---|
| Formats | PNG, JPEG, WebP |
| Maximum size | 5 MB per image (compress bigger photos before uploading) |
| Where they go | the `detective-case-assets` Storage bucket, under `cases/<case-id>/<type>/…` |

Every image is named after its own contents, so uploading the same picture twice never creates a
duplicate — the second attempt simply reuses the first copy.

## Add or change the cover image

1. Open **Admin → Detective Studio** and choose the case.
2. In **🖼️ صورة الغلاف · Cover image**, click **ارفع صورة / Upload image**.
3. Pick the file. While it uploads you will see *Checking → Preparing → Uploading → Saving*.
4. On success the preview appears with **✓**. This cover is what players see in the case catalog and on
   the case page.
5. To change it later, click **استبدال الصورة / Replace image** — the old file is removed automatically
   once the new one is saved. **حذف الصورة / Remove image** clears it.

## Add a scene image

**New scene**

1. In **➕ مشهد جديد · New scene**, fill in the English and Arabic scene titles.
2. Upload the scene picture with **ارفع صورة / Upload image**. **Add scene** stays disabled until the
   image is uploaded, because a scene cannot be published without one.
3. Click **Add scene**. Now drag on the picture to mark the clues (hotspots).

**Change a scene picture on an existing scene**

1. Select the scene tab, then use the field above the picture.
2. **Replace image** keeps every clue where it was: clue boxes are stored as percentages of the image,
   not as pixels. If the new picture is a different shape, check the boxes afterwards and adjust them.

## Add a close-up for a clue (optional)

1. Select a clue on the scene picture (or in the clue list on the side).
2. In **صورة مقرّبة للدليل · Clue close-up**, upload a zoomed picture of just that detail.
3. It is shown in the report as the enlarged view of the clue.

## Rules that protect your work

* An image is only deleted after the case stops pointing at it, and only if no other scene or clue still
  uses it. If you see *"still used elsewhere so it was kept"*, the file stayed on purpose — nothing broke.
* If an upload is interrupted, try again with the same file: it reuses the same stored copy instead of
  creating a second one.
* A failed save never leaves a broken picture: the just-uploaded file is discarded and the previous one
  stays in place.
* Images uploaded here are served from a public bucket, so anyone with the exact link can open one. Do not
  put anything confidential in case art.

## If something goes wrong

| Message | What to do |
|---|---|
| Unsupported file type | Convert to PNG, JPEG or WebP. Animated GIF and SVG are refused. |
| File is larger than 5 MB | Resize or compress the picture, then upload again. |
| The upload failed. Check the connection… | Your session or network dropped; try again — retrying is safe. |
| The image uploaded but saving failed | Try again; the duplicate will be detected, so nothing is uploaded twice. |
| That image belongs to a different case | You are editing a case while its picture came from another case. Reload the case and upload again. |

Uploads are refused for anyone without `story.manage`, so a player can never change case art even if they
open the Studio URL directly.
