# Scavenger hunts

Hunts, badges and NFC dots come from three tabs of the master Sheet. They publish
automatically like trail data, but separately: a mistake in a hunt tab never blocks
trail updates, and a trail mistake never blocks hunts.

## Set up the tabs once

Add three tabs with exactly these names and import the starter rows from
`scripts/fixtures/hunts/` into them. Until all three exist, the status page says
**Hunt tabs not added yet**.

| Tab | One row is | Columns |
|---|---|---|
| `Badges` | A badge visitors can earn at a park | `badgeKey`, `badgeName`, `location`, `status` |
| `Hunt Items` | One thing to find | `itemKey`, `badges`, `order`, `title`, `instructions`, `type`, `status`, `lookFor` |
| `Hunt Dots` | One physical NFC dot | `code`, `itemKey`, `location`, `status` |

Use lowercase words joined by hyphens for `badgeKey` and `itemKey`. Never rename or reuse
one: phones remember what was found by these keys. `location` is the park's ID from the
Locations tab.

## Badges and items

- `badgeName` is the name shown on the badge. Several badges may share a name or a park.
- `badges` lists the badges an item counts toward, separated by commas:
  `lions-pride-park, birds`. A badge may have any number of items.
- If two badges at one park share an item, finding it once counts for both.
- `type` is `photo` or `nfc`. An `nfc` item needs an Active dot at the badge's park.
- `lookFor` is optional, for photo items: `spiderweb`, `flower`, `leaves` or `nature`. If a
  photo doesn't seem to match, the app asks "Use this photo?" It never refuses one.
  Android cannot check `spiderweb`.
- A photo taken with the camera more than 400 m from every mapped trail point and place at the
  badge's `location` gets the same question, if the visitor already allows precise location.
  Photos chosen from the library are not checked for place.
- Titles, instructions and order can change at any time. Earned badges keep the wording and
  photos they were earned with.

## Status

| Status | Badge | Item or dot |
|---|---|---|
| `Draft` | Hidden. Opens only from one of its dots or codes, marked **Preview**, and earns no badge | Included in Draft badges only |
| `Active` | Shown to everyone | Included |
| `Retired` | Removed; people keep badges they earned | Removed |

To launch a badge: install its dots, tap each one while the badge is Draft, then change its
status to `Active`. Preview progress is not carried over.

A dot in a Draft badge needs an internet connection, since the phone must check whether the
badge has gone live. Active badges work offline once the app has loaded them. Phones look
for changes each time the app is opened.

## Dots

Use NTAG213 or larger stickers; on metal, use on-metal ones.

1. Make up a 5-character code from `23456789ABCDEFGHJKMNPQRSTUVWXYZ` (no 0, 1, I, L or O)
   and add a row to `Hunt Dots`.
2. With a phone app such as NFC Tools, write one **URL** record:
   `https://trails.warringtoneac.org/hunt/t/?c=CODE`.
3. Tap it with an iPhone and an Android phone. Some phones show a notification to tap.
4. Lock the dot so it can't be rewritten. This is permanent.
5. Print the code beside the dot for phones without NFC.

To replace a lost dot, write the same code to a new one.

### Starter dots

| Park | Item | Code | Link |
|---|---|---|---|
| Lions Pride Park | Blue Bird House | `XZPNH` | `https://trails.warringtoneac.org/hunt/t/?c=XZPNH` |
| Lower Nike Park | Blue Bird House | `UVRQE` | `https://trails.warringtoneac.org/hunt/t/?c=UVRQE` |
| Mill Creek Park | Blue Bird House | `XGKJG` | `https://trails.warringtoneac.org/hunt/t/?c=XGKJG` |
| Weisel Preserve | Blue Bird House | `PZATS` | `https://trails.warringtoneac.org/hunt/t/?c=PZATS` |
| Lions Pride Park | Purple Martin Gourd House | `P2ZKU` | `https://trails.warringtoneac.org/hunt/t/?c=P2ZKU` |
| Lions Pride Park | Wetland sign | `6H5JU` | `https://trails.warringtoneac.org/hunt/t/?c=6H5JU` |
| Lions Pride Park | Pollinator Garden | `G8WV6` | `https://trails.warringtoneac.org/hunt/t/?c=G8WV6` |
| Lower Nike Park | Bird Blind | `T3KNY` | `https://trails.warringtoneac.org/hunt/t/?c=T3KNY` |
| Lower Nike Park | Chimney Swift Tower | `Z6MWW` | `https://trails.warringtoneac.org/hunt/t/?c=Z6MWW` |
| Lower Nike Park | Pollinator Garden | `8FKAG` | `https://trails.warringtoneac.org/hunt/t/?c=8FKAG` |
| Mill Creek Park | Bird Blind | `Q8THH` | `https://trails.warringtoneac.org/hunt/t/?c=Q8THH` |
| Mill Creek Park | Bat House | `TGR8H` | `https://trails.warringtoneac.org/hunt/t/?c=TGR8H` |
| Weisel Preserve | Wetland sign | `634QR` | `https://trails.warringtoneac.org/hunt/t/?c=634QR` |
| Weisel Preserve | Pollinator Garden | `C73JX` | `https://trails.warringtoneac.org/hunt/t/?c=C73JX` |

## For developers

`scripts/check_hunts.py` validates the tabs and builds `server/api/hunt/v1/hunts.json`;
`scripts/hunts.py --check FILE` checks a file against the contract. The
[schema](../../server/api/hunt/v1/schema.json) is immutable once published: a new field
needs `server/api/hunt/v2/`. Both apps bundle a copy of `hunts.json` for a first launch
without signal, so refresh both copies before a release. `android/simulate_hunt.sh CODE`
and `ios/simulate_hunt.sh CODE` act as a dot.

The two apps' hunt rules are separate code with matching tests (`HuntTests.swift` and the
Android `hunt` test package). Change them together.
