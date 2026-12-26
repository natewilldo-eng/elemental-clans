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

## Keeping control of copies (decided: Steam only)

- Sell and test through Steam alone; no loose zips, no other shop. Closed test: Steam Playtest.
- The game starts only through Steam, and the host checks with Steam that each guest owns it or has a Family Pass host. This is code to write.
- Take out of the public build: the updater (it hands the whole game to guests), joining without Steam, and the zip packages.
- Before anything is public: make the GitHub repository private, write the licence for players, ask a lawyer about registering copyright and the name.
- No lock is perfect. Steam's own says it stops casual copying only, and advises features that need a real copy: here, playing together.
  (https://partner.steamgames.com/doc/features/drm, https://partner.steamgames.com/doc/features/auth,
  https://partner.steamgames.com/doc/features/playtest)

## Steps

| # | Step | Who | Done when |
|---|------|-----|-----------|
| 1 | Choose the name; trademark search | You (a lawyer for the last word) | A name nobody else uses for games |
| 2 | Decide who publishes: yourself or a company | You (ask an accountant) | Name, tax and bank papers agree |
| 3 | Make the GitHub repository private | You | Nobody else can open it |
| 4 | Steam account, papers and fee | You | We have an app number to build with |
| 5 | Public build: no AI, no built-in updater, proper release program instead of the Godot editor program, crash notes | Claude | Runs on a PC that never had Godot |
| 6 | Steam in the game: starting through Steam, invites, connections between homes, checking that guests own it | Claude; you test between two homes | An evening without a drop |
| 7 | Family Pass and the free guest edition, once Valve agrees | You ask Valve; Claude builds | One pass brings in 3 others, and no more |
| 8 | Play on other PCs: different graphics cards, slow laptops, a first hour with someone who has never seen it | You and friends; Claude fixes | It runs well on all of them |
| 9 | Closed test with Steam Playtest: you approve who gets in | Both | 5 to 10 families have played for a few weeks |
| 10 | Store page: pictures, short film, description, age questions, AI questions | Both | "Coming soon" is public |
| 11 | A free demo, perhaps in one of Steam's demo festivals | Both | People add it to their wishlists |
| 12 | Release, then small updates and seasonal packs | Both | |

The Mac version fits after step 9. It needs a Mac to test on.

## What it costs and how long the stores take

| What | Cost | Waiting |
|------|------|---------|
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
- **Price (planned).** $14.99 a person; a family pack for up to 4 players at $29.99. Steam does not let anyone create packages that hold several
  copies of one game, so there the family pack would be the game plus a "Family Pass" extra for about $15: whoever has it can bring up to 3
  others, who use a free edition that can only join. To check with Valve before building it.
  (https://partner.steamgames.com/doc/store/application/packages)

## Sources

- https://aistudio.google.com/docs/terms (Gemini API terms)
- https://partner.steamgames.com/doc/gettingstarted/onboarding, https://partner.steamgames.com/doc/gettingstarted/appfee,
  https://partner.steamgames.com/steamdirect
- https://store.steampowered.com/app/983970/Haven/
- https://www.pcgamer.com/software/ai/steam-updates-ai-disclosure-form-to-specify-that-its-focused-on-ai-generated-content-that-is-consumed-by-players-not-efficiency-tools-used-behind-the-scenes/
- https://developer.apple.com/programs/
- https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule
- https://github.com/expressobits/steam-multiplayer-peer, https://github.com/GodotSteam/GodotSteam
