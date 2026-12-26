# Launching Haven

Written 2026-12-25. What it takes to go from a family game to one that strangers can buy or download, in order.
Prices and rules were read on that day: look again before paying or signing anything. Not legal advice.

## What has to change first

1. **The AI villagers cannot ship as they are.** Google's Gemini API terms (effective 23 March 2026) do not allow it in an
   app "directed towards or is likely to be accessed by individuals under the age of 18". Haven is a family game, so the
   public version ships without it: villagers keep their written lines, which the game already falls back on. Another
   service would need its own terms read for children's use, and a parent's consent.
2. **The name.** There is already a game called Haven on Steam (The Game Bakers, 2020). A name of our own is needed, with a
   trademark search, before any store page, logo or web address. "Elemental Clans" and "Aetherhaven" are candidates to check.
3. **Playing over the internet.** Today it is the home network only. On Steam, invites and connections between homes can go
   through Steam itself; there are Godot add-ons for that, still to be tried with Godot 4.4 and our own network code.
4. **Updates.** The built-in updater takes updates from the host's PC. Stores update games themselves, so it is switched off there.

## Decided: small worlds, no big server

Haven is for 2 to 6 players: families and small groups of friends. Every world runs on the PC of whoever hosts it, as it does now; there is
no central server, and none to pay for. On Steam, friends join by invitation and Steam carries the traffic between homes. No public
list of games. A world is open only while its host plays. Copies from outside Steam keep to the home network. The limit today is a
host and 8 others: set it to 6 in all for the public version, and test with 6.

## Steps

| # | Step | Who | Done when |
|---|------|-----|-----------|
| 1 | Choose the name; trademark search | You (a lawyer for the last word) | A name nobody else uses for games |
| 2 | Decide who publishes: yourself or a company | You (ask an accountant) | Name, tax and bank papers agree |
| 3 | Public build: no AI, no built-in updater, proper release program instead of the Godot editor program, crash notes | Claude | Runs on a PC that never had Godot |
| 4 | Play on other PCs: different graphics cards, slow laptops, a first hour with someone who has never seen it | You and friends; Claude fixes | 5 to 10 families have played an evening |
| 5 | Closed test on itch.io: only people with a key can get it | You (account); Claude (package, page text) | Feedback for a few weeks |
| 6 | Internet play with invites | Claude; you test between two homes | An evening without a drop |
| 7 | Steam account, papers and fee | You | Store page can be edited |
| 8 | Store page: pictures, short film, description, age questions, AI questions | Both | "Coming soon" is public |
| 9 | A free demo, perhaps in one of Steam's demo festivals | Both | People add it to their wishlists |
| 10 | Release, then small updates and seasonal packs | Both | |

The Mac version fits after step 5. It needs a Mac to test on.

## What it costs and how long the stores take

| What | Cost | Waiting |
|------|------|---------|
| itch.io | Free; you choose its share of sales (10% unless changed), plus the payment company's fee | None found |
| Steam | $100 for each game, credited back after $1,000 of sales | Tax and identity check up to 30 days; "coming soon" page at least 2 weeks; each review 1 to 5 days; a wait after paying the fee (21 days on Steam's page when read directly, 30 in a search result) |
| Apple (only for a Mac version without warnings) | $99 a year | |

## Children and privacy

- In the US, COPPA covers online services aimed at children under 13. The amended rule had to be met by 22 April 2026. The simplest
  way to stay clear of most of it is what Haven does now: no accounts, no ads, nothing sent to us.
- Internet play changes that: strangers, names and signs. Plan: play by invitation only, no public list of games, no typed chat.
- A short privacy page is needed for the stores. A lawyer should read it, and the plan for children, once before release.

## Other things to settle

- **How it was made.** Steam asks about AI-made content that players see or hear. Haven's pictures, sounds and words were made by code
  written with an AI, so answer that honestly. Tools used only behind the scenes need not be listed.
- **The code is public on GitHub.** Anyone can read it. Make it private before selling, or choose a licence on purpose.
- **Licences.** Godot and Voxel Tools (both MIT) allow selling; their notices are already in the package. The Bible text (WEBBE)
  and the carols are in the public domain. Everything else was made by the project (ASSETS.md).
- **Price.** Not decided. Families need a copy for each PC, so consider a low price or a family bundle.

## Sources

- https://aistudio.google.com/docs/terms (Gemini API terms)
- https://partner.steamgames.com/doc/gettingstarted/onboarding, https://partner.steamgames.com/doc/gettingstarted/appfee,
  https://partner.steamgames.com/steamdirect
- https://store.steampowered.com/app/983970/Haven/
- https://www.pcgamer.com/software/ai/steam-updates-ai-disclosure-form-to-specify-that-its-focused-on-ai-generated-content-that-is-consumed-by-players-not-efficiency-tools-used-behind-the-scenes/
- https://itch.io/docs/creators/payments, https://www.itch.io/docs/creators/access-control, https://itch.io/updates/introducing-open-revenue-sharing
- https://developer.apple.com/programs/
- https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule
- https://github.com/expressobits/steam-multiplayer-peer, https://github.com/GodotSteam/GodotSteam
