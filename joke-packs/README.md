# Publishing a joke pack

The app reads `joke-packs/v1/catalog.json` from the Dad Jokes GitHub Pages site. The four built-in packs are part of the app bundle.

1. Pick a permanent lowercase slug, such as `campfire`. Set up a non-consumable in App Store Connect with product ID `com.mimikmeapps.dadjokes.pack.campfire`. Set its name, price, availability, and review screenshot. For local purchase testing, add the matching product to `Dad Jokes.storekit`.
2. Add a catalog entry with the shape below. Write `joke-packs/v1/campfire-1.json` as a JSON array containing every joke, including the exact preview entries. Set `jokeCount` to the actual array size. Give each joke a permanent ID within the pack. Omit `punchline` for a one-liner. For a knock-knock joke, use `"kind": "knockKnock"` and put the caller’s name in `setup`.
3. Publish the pack file and the updated catalog to GitHub Pages together. Confirm the catalog and pack file load over HTTPS. StoreKit must return the product in the customer’s storefront for it to appear for sale in Encore. New products can be reviewed separately after Apple approves the app’s first non-consumable.
4. Keep the same pack slug and joke IDs when updating the pack. Increment `revision` and publish the full pack under the new filename before updating the catalog. A purchaser can use **Add to Library** again to import newly added jokes. To retire a pack, set `isListed` to `false` and keep its entry and file available for purchasers.

Each pack has three to five preview jokes. The app uses the catalog for preview text and StoreKit for pricing and purchase verification. GitHub Pages files are public. The app requests the full pack after verifying the purchase.

```json
{
  "slug": "campfire",
  "name": "Campfire",
  "description": "Dad jokes for the campfire.",
  "category": "Campfire",
  "jokeCount": 12,
  "revision": 1,
  "previews": [
    {
      "id": "pitched-a-tent",
      "setup": "Dad said he pitched a tent for our camping trip.",
      "punchline": "I asked if the tent had any notes on his presentation."
    },
    {
      "id": "campfire-seats",
      "setup": "Dad made us reserve seats around the campfire.",
      "punchline": "He said it was a hot ticket."
    },
    {
      "id": "light-packing",
      "setup": "Dad told me to pack light for camping.",
      "punchline": "Apparently three flashlights is too much light."
    }
  ]
}
```
