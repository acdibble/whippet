# CloudKit

Whippet uses the container `iCloud.codes.dibble.whippet`. Debug builds (Whippet Dev) use its Development
environment and releases use Production. The schema is edited in Development, usually by saving a record from Whippet
Dev, and deployed to Production in the [CloudKit Console](https://icloud.developer.apple.com).

## Private database: clipboard sync

Everything lives in the zone `Whippet`. Record names are `clip-`, `calc-`, `link-` or `key-` followed by an HMAC under the
zone's key, so they reveal nothing.

| Record type | Fields | Notes |
|---|---|---|
| `Clip` | encrypted: `contentHash`, `kind`, `text`, `ocrText`, `copiedAt`, `updatedAt`, `timesCopied`, `pinnedAt`, `sourceBundleID`, `imageWidth`, `imageHeight`, `imageBytes`; asset: `image` | The image asset is encrypted with AES-GCM before upload. An image copied as a file in Finder has its path in `text`. Copied files (kind `file`) are never uploaded. |
| `Calc` | encrypted: `expression`, `answer`, `mode`, `calculatedAt`, `updatedAt` | |
| `SyncKey` | encrypted: `secret` | One record, `sync-key`, holding the key for record names and images. |
| `Link` | encrypted: `uuid`, `name`, `keyword`, `template`, `appBundleID`, `createdAt`, `updatedAt` | Quicklinks, from 0.8.0. Record names are `link-` and an HMAC of the UUID. |
| `Key` | encrypted: `name`, `shortcut`, `updatedAt` | Hotkeys, after 1.7.2, only while Include Shortcuts is on. `name` is the KeyboardShortcuts name, such as `quicklink.<uuid>`, and `shortcut` its JSON, missing when the hotkey was cleared. Record names are `key-` and an HMAC of the name. |
| `ClipboardItem`, `Calculation` | | Used before 0.3.0 and no longer read or written. Production can't delete them. |

The private database ignores security roles, but every type above must still have **no access for any role**, so
nobody can create records of these types in the public database.

## Public database: feedback

| Record type | Fields | Indexes |
|---|---|---|
| `Feedback` | `sealedKey` (Bytes), `sealed` (Bytes), `handled` (Int64); from 0.10.4 `attachments` (Asset List) and `attachmentCount` (Int64); before 0.6.0 also `message`, `email` and `details` (String) in plain text | `recordName` Queryable, `createdTimestamp` Sortable, `createdBy` Queryable |

From 0.6.0, the message, email and system details are sealed with HPKE to the public key in `WhippetFeedbackPublicKey`
(`project.yml`). Only the admin's private key, kept in iCloud Keychain and created in Settings › Developer, opens them.
From 0.10.4, each attached image is sealed the same way, separately, as one asset in `attachments`; `attachmentCount`
is plain so the admin pane knows to fetch them.
The roles below are still the first line of defence, and the only one for feedback sent by earlier versions.

| Record type | `_world` | `_icloud` | `_creator` | `Admin` |
|---|---|---|---|---|
| `Feedback` | none | Create | Read | Read, Write |
| `Clip`, `Calc`, `Link`, `Key`, `SyncKey`, `ClipboardItem`, `Calculation`, `Users` | none | none | none | none |

CloudKit gives a new record type `_world` Read, `_icloud` Create and `_creator` Write by default, so every new type needs
its roles set by hand.

`Admin` is a custom role. Assign it to the admin's `Users` record in each environment separately, since role
assignments are data rather than schema.

## Before each deploy to Production

1. Compare every record type's security roles in Development with the table above, especially any type added since
   the last deploy.
2. Check that `Feedback` has the indexes above.
3. Deploy the schema to Production.
4. Check the roles in Production match too, then send feedback from a release build and confirm it arrives sealed.
