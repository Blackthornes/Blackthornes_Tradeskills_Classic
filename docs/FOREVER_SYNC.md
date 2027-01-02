# Forever sync

Where this Classic Era copy stands against Forever Tradeskills
(`Blackthornes/Blackthornes_Tradeskills`). Forever is only ever read from here.

Last Forever commit copied over: `741a541` (Forever main, 2027-01-02; only the ideas below).
The first copy was made from `94517cf` (Forever main, the merge of its
PR #964, 2026-10-24). This copy was made from it with its history on
2026-10-24.

Copied over since, one at a time:
- `42521d9` Start release posts with the game name (2026-10-24, copied
  by hand with "Classic Era" in place of "Forever"; see
  `docs/CLASSIC_DIFFERENCES.md`).
- `6ee89ef`, `91ce852` Sending disenchants and recipe levels to
  Blackthornes, and faster (2026-10-26, `Logic/Contribute.lua` taken whole
  with Classic's own recipients, realm check and region; see "Sending data
  to Blackthornes goes to Era characters").
- `aba4139` Road to 300's "Pick By:" drop-down, Lowest Cost or Real Cost
  (2026-10-27, from Forever's testing branch, taken whole; it sits beside
  Classic's nearest-trainer pick from PR #43).
- Up to `57fb2bc` (Forever main, 2026-10-28), cherry-picked:
  - `6073644` Shuffles on the Profit tab, taken whole.
  - `05b616d`, `87123d2` Price limits: Highest, When Cheaper and percent
    floors, with their screens on the Prices tab and in list rules.
  - `803650f`, `fbac807`, `40e2fbf`, `328fbf8` the gold fold gem on the
    sell drawer and craft queue pane, and the house frame on the mail
    panels and Goal reached window.
  - `cadbb0c` Click Again on confirm buttons, List It or Skip on the
    listing pop-up; `1e6e117` the French and Spanish item line fix.
  - `7c449e3` the shared table built less often, a big one waited on
    longer, with Classic's own recipients, realm check and region kept.
  - `1213b7e` Arrow Size, with 65% as Era's usual size (see
    `docs/CLASSIC_DIFFERENCES.md`).
  - `f73ac60` Ask Before Listing, blended with Classic's #47 (see
    `docs/CLASSIC_DIFFERENCES.md`).
  Left out: `fcd2720` (Forever's recipient names), the changelog and
  release PRs, and `deploy.ps1`. Already here: Price Order, QueueLearned,
  the five-minute hello and Pick By.
- `b974d36` One minimap button for every Blackthornes addon (2026-10-28,
  Forever PR #1015, cherry-picked as it is; `UI/SharedMinimap.lua` and its test
  are the same in all five Classic repos).
- `9d90d31` Shared minimap button shows the Blackthornes thorn B (2026-10-29,
  taken as it is: `UI/SharedMinimap.lua` at FILE_VERSION 2,
  `Media/Frame/MinimapBadge.tga` and `tools/make_minimap_art.py`, the same
  in all five Classic repos).
- `cdc19b2` Slim the shared minimap menu: names only, sized to fit (2026-10-29,
  taken as it is: `UI/SharedMinimap.lua` at FILE_VERSION 3 and its test, the
  same in all five Classic repos).
- `97f8633` Time arrow flights by their real length (2026-10-29, as it is).
- `6c323db` Show the way lays our own map marker (2026-10-29; Forever's own
  zones left out of `ZONE_MAPS`; `UI/SpotMarker.lua` is the same in Farmer,
  Butler, Tradeskills and Pets Classic).
- `dea75f5` (Butler's) the way there card's rows grow when a step wraps
  (2026-10-29, `UI/TravelCard.lua` only).
- `7e928b9` Sale Total counts up in the drawer header as you list
  (2026-10-29, Forever PR #1027). `UI/SaleTotal.lua` and its test taken
  whole; Classic's own plaque from PR #50 goes, with its scan calls in
  `UI/Main.lua` and its words. The Settings row stays where Classic had it.
  The Sell list's title and summary leave the gold out while it shows, as
  Forever's had since its band.
- `d163db1` One look across the five addons (2026-10-29, Forever PR #1035):
  `UI/HouseKit.lua`, `UI/RowMenu.lua`, `UI/Notice.lua` and
  `UI/SharedChoices.lua` as they are (the same in all five Classic repos),
  the row menus, hover hints, Title Case buttons, the General page, the
  scan chip and Scan Auctions, the Prices tab's Stats view and the gold
  plaque on Buy Materials and Sell Marked. `UI/Plaque.lua` is the shared
  Classic copy (Farmer, Pets, Equipment). Kept Classic's: the real tabs on
  the Profit and Level Up switches (from #67 to #75), the TOOLTIPS page,
  and no version line past the portrait. The drawer's view tabs are Sell,
  Buy, Lists and Auctions; Favors never shows without Merchant's Favor.
- `41442e1` One Window steps aside for an open letter (2026-10-31): docked at
  the mailbox it moves beside the letter and back, and tells side panels
  when it docks, moves or undocks (`SharedWindow.Watch`, `DockedFrame`).
  `UI/SharedWindow.lua` is FILE_VERSION 5, the same in all five Classic
  repos. The queue's mail panel (`UI/QueueMailPanel.lua`) sits past the docked window at the mailbox, with `tools/test_queuemaildock.lua`.
- `18449eb` Bypass Disallowed Postings (not taken, 2026-10-31): Classic asks
  on the List click instead, with the List It or Skip box (see
  `docs/CLASSIC_DIFFERENCES.md`).
- `34b9a6a` Bypass Disallowed Postings, taken 2026-11-02 as "List Anyway:"
  (`postAnyway`, off unless ticked), blended by hand into Classic's
  `Logic/Posting.lua` beside the List It or Skip box; the label is
  translated fresh in all five locales, `tools/test_postanyway.lua` as is.
- `0df1229` Disenchant results on the tooltip show what one of each is
  worth ("%s each"), kept with Classic's header and Disenchant check.
- Picked fix (2026-11-07, the owner said yes): the folded One Window opens
  full after docking (Forever's shared `UI/SharedWindow.lua` fix, here at
  FILE_VERSION 8, the same in all five Classic repos).

- Forever catch-up of 2026-11-15 (the owner said do the week's ideas):
  about 60 commits from Forever main up to `d5455e9`, cherry-picked one at
  a time with Classic's code kept where they met: money box Tab keys,
  vendor pin icons, the second account's characters, whether Tradeskills
  opens by itself at the auction house and professions, the Sell list's
  skipped rows and Hidden Items window, Crafted Only and no greys on Sell,
  the account link's craft queue, sales, shopping lists, prices and last
  synced (kept beside Classic's Friends box), Road to 300 for Cooking,
  First Aid and Fishing, price graphs in Recipes to Learn and Your Time,
  the Sales tab's By Item view, Bought For on tooltips, Demand in Recipes
  to Learn, queue cast time, Road to 300 skip and trainer, where profit
  comes from, gold an hour, Disenchant Results in chat, Export and Import
  Prices, bind on pickup material costs, dropped professions, Profit by
  method by profession and character, Goblin Gold's goal window, Craft
  Next skipping crafts away from a tool, queue pause and moves, and Craft
  Cost and Profit. Missing words came from Forever's locale files by key.
  Not taken: `695619e` Buy Sets (the modern auction house) and `3671228`
  Ignore Deposit (Forever's deposit rework). Snipe, My Auctions, Auction
  Tracker, Legacy, writs and data refreshes were left out on purpose.

- Forever catch-up of 2026-11-30, part one (the 2026-11-21 idea check,
  the owner said do it): the Bought view, Post at Minimum Profit and its
  trade goods fix, Minimums by Profession with a Disenchanting row, All
  Recipes and Keep in Stock, the recipe wishlist, Used In tooltips, Craft
  First, Craft Messages, Butler's Level Up materials, the guild and realm
  Chat Notice, the other account's prices on the tooltip, the Profit:
  choice on Recipes to Learn, smithing recipes sent to the right trainer,
  the wrapped clock cooldown fix and Road to 300's fixes (owned materials,
  no Get Everything row, recipes needing a standing left off, Edges and
  Band). Era's silver rounding kept in every pick. Not taken: Snipe,
  `30d252a`, `664f2af`, `42232e4` and `b401ad9` (Forever's trainer recipe
  lines, `Logic/TrainerRecipes.lua`), `6345c35` (the yield hover, a
  feature Era lacks), and the seen recipe vendors as places
  (`VendorPins:RecipeSellers`).

- Forever catch-up of 2026-11-30, part two (the 2026-11-28 idea check):
  the game's Options AddOns list entry, Row Size, Upgrades Only in the
  profession window and the queue, Queue from the Sell list, Road to 300
  naming the city for Undercity, Thunder Bluff and Darnassus trainers,
  Lowest After Selling, other specialties' and cooldown recipes left off
  the road, Stop At, Fewest Materials, No Auction House, Skip and Queue To
  on the road, recipes kept off before their skill (by the English name),
  the Price History button on the Sell list, Queue Sort By and the Queue
  Done Sound, and every material in the Recipes to Learn pane. Newest taken:
  `6f7f381`. Not taken: `247415f` (packed price readings) and `a6b288d`
  (Tidy Up), both needing Forever's flat price history; `56d51a2` (How This
  Profit Adds Up), which leans on a run of Forever profit changes Era left
  out; `272903c`, `c28b613` and `fb0566e` (Forever-only settings); the
  Forever skill numbers and Legionite transmute in `8106ae6`; trainer
  recipe lines, the enchant window and Snipe.

- Forever catch-up of 2026-11-30, part three (speed fixes and Butler's
  calls): list rows placed and painted only when they changed, the Sell
  list following on the next frame and not built again each second of a
  scan, picking a tab doing less in one frame (Prices keeps its sorted
  rows, Profit ranks a few recipes a frame, with its test), the Profit
  search narrowing the ranking already worked out, windows following the
  bags half a second after they settle, plain item names kept once worked
  out, a sale's name matched without copying every recipe, and for the
  sisters `Butler:Holdings()`'s `auctions`, `Butler:MakersOf`,
  `Butler:Disenchanter` and `SetDisenchanter`, and `Prices:OnSale`. Newest
  taken: `5d09c8c`. Not taken: `2d35e38` and `5de32df` (scans writing
  prices over frames), which need Forever's own CommitScan; `e5b5502`,
  `e4c996c`, `472d72b` and `d93b21e` (the Prices tab's search, movement and
  row speed-ups), built on Forever's suffix rows Era's Prices tab lacks;
  `3f0cbc1` and `48867ba` (Level Up and Disenchanting over frames), whose
  tests lean on Forever-only screens; `06a2641` (Profit tab lists), on the
  How This Profit Adds Up pane left out before; and `9ddf33b` and `f964029`
  (Butler's Level Up materials and recipes for alts), which Butler Classic
  does not ask for yet.

- Forever catch-up of 2026-12-06 (Forever main up to `91c6c43`): Road to
  300's fixes (no recipe before its skill, no transmutes, quest recipes,
  drops, where the road stops, another specialty's trainer never), every
  material in the Recipes to Learn pane, Butler's materials and recipes for
  alts and his job fixes (no materials asked twice, clear a job at its
  source, Craft rows skip ignored crafts, Fill Mail takes the named
  version), the craft queue kept to this realm and side, Shift-click + to
  queue what the bags make, Keep on This Character holding the bank too,
  Vendor Price For:, List At:, Undercut By for drops, Show Waiting, the Sell
  list never above your own cheapest listing and holding what Butler keeps,
  Keep Kept Items Out of Crafts, kept items counting for your own crafts,
  Bought and Broken on the Disenchanting tab, the price graph reaching back
  over the days scanned, a random green priced from its own suffix (Era
  links), Craft Next following Road to 300, Learn Next shown over a few
  frames, list first with your own price, Worth More As on tooltips and
  weighed against the listing price, a queued craft's click showing only
  its materials, Buy Materials buying what the auction house sells for less,
  smelting ore for bars, Bind on Pickup crafts never priced at the auction
  house with the new Bind on Pickup switch, each listing's deposit on the
  Sell list, profit numbers green or red, the item ID handed to Farmer with
  a goal, realms saved as "?" fixed, and the less-CPU fixes that fit Era.
  Newest taken: `ed12f29`. Not taken:
  - #1518 already in Classic
  - #1542 Classic has its own List It box for one stack
  - #1573 the craft pane's round button: Classic's pane has no round button
  - #1578 builds on Forever's C_AuctionHouse sell-info answer (steady), not in Era
  - #1580 wait wording on Forever's Sell list rows; Era's held rows and vendor check differ
  - #1648 builds on Forever's sold log and uncounted Other sales in Profit by method (not in Era)
  - #1523 suffix price history, Classic graph has no suffix history
  - #1535 item's own Most I'll Pay rides on Snipe's list boxes and C_AuctionHouse buy box, not on Era
  - #1548 (part): Forever's drop-only trainer recipes left out; Era's trainers teach them. Undercity pin fix taken.
  - #1552 Quick List rides on Forever's in-drawer confirm; Era posts through the auction slot and its own box
  - #1551 second yes for a listing is C_AuctionHouse only, not Era
  - #1553 (part): name from the bag link taken; Forever's late-name row redraw left out (no RedoRow/KeepSteady on Era)
  - #1585 (part): realm share and after-scan disenchant message over frames left out; both build on Forever's earlier over-frames work Era did not take
  - #1589 camp stations and rods come from Forever's recipe tables (Data/ForeverRecipes.lua), which Era doesn't load
  - #1605 Still listing message builds on Forever's earlier StillListing and PassOver work, which Era does not have
  - #1613 (part): the vendor lookup speed-up is for RecipeSellers, which came with Forever's trade camp recipes and is not in Era; the kept recipe list came over
  - #1617 the auto scan's quick scan (quickOnly) is Forever's own; Era scans through its older auction house
  - #1621 listing from a locked copy in the game's Sell slot is Forever's auction house path, which Era does not have
  - #1624 lesser transmutes with their own hour wait are Forever's; Era has none, and it builds on Forever's Cooldowns.Counts
  - #1635 opening a profession window without a hitch builds on Forever's one window Crafting tab and dock tabs, which Era doesn't have.
  - #1637 (part): Sells In pairing is for Forever's daily price list; the Weaponsmith Recipes to Learn fix came over.
  - #1672 Goblin Gold's Goal and Left under the bar builds on Forever's newer bar layout, which Classic doesn't have; a new look needs its own mockup.
  - #1686 bringing the main window forward after the one window builds on Forever's window swap (test_swapwindows), which Classic doesn't have.
  - #1694, #1697 (changelogs and Forever's vendor spots), #1695 (the shared
    arrow file, synced by hand across all five), #1696, #1699 and #1701
    (Polestar and Keep On Hand, which Era doesn't have), #1698 (Forever's
    notes).

- 2026-12-19: The shared SharedWindow fix from Farmer `acb1251` (the one
  window stays shut after a close on leaving a vendor; Classic FILE_VERSION
  11, with its test). Not taken: `4c4c5dc` and `0de22a5` (Classic
  Tradeskills has no UI/Veil.lua), `ef831dc` (Forever's Vendors opening) and
  `f8f7ecf` (Classic has no switches or toggle chips).
  The same day, from Forever up to `39edb1a`, picked one by one (not every
  commit up to it was looked at, so the line at the top stays):
  `865b2d0` and `e24cef5` (no more `GetItemLocations`, which crashed Macs;
  one copy kept per set), `11a2fef` (Forget Character tells Butler),
  `640ccb6` (`Profit:AnalyseCounted`), `2577509` with the Cost part of
  `b5c360e` (cooldown crafts left out of the queue's sub-crafts and the
  output index; this takes the cooldown part `c90803f` came without),
  `03fdfac` (the wheel stops while the drawer is folded), `89b0532` and
  `3dbc7c2` (vendor prices from an old build read again, a vendor's
  refusal saved, flips counted on that), `8c7ecf3` (Disenchant Results on
  every character), `4e18246` (Farmed split by Skinning, Mining and
  Herbalism; no new Farmer call, it reads the item's class),
  `9b2e50e` and `38c4ddf` (a drawer row's icon opens its price history;
  Classic has no crate rows, so that hint was left out) and `7802a05` (the
  Key Bindings section). Not taken: the Forever item prices that came with
  `89b0532` and `3dbc7c2` (Forever data), `d54069b` (Classic's Profit has no
  game counts or not-needed parts), `7275848` (Classic has no per-line
  value switch, and turning Value off already drops every line), `39edb1a`
  (Classic shows no side by side chance and already rounds to one
  decimal), the Cooldowns `entry.seen` part of `b5c360e` (Classic has no
  `seen`), and the Snipe and Disenchant Quick Buy keys of `7802a05`
  (Forever's newer auction house).

Every catch-up reads `docs/CLASSIC_DIFFERENCES.md` first, and the PR that
brings Forever commits over updates the line above to the newest one it took.
- Shared travel and arrow files, the same in all five Classic repos
  (2026-12-06): `56ef6fa`, `9a4b4fa`, `c966260`, `b44f7eb`, `837b2c9`,
  `f5a2a54` and `47bd0bd` (Farmer's; the same files here): mage portals and teleports, Walk
  Around Danger, roads and paths (`Data/TravelPaths.lua`: six walked
  borders, all in zones Era shares), the trail, steadier steps, boats and the
  corpse run, with "Use Teleports:", "Walk Around Danger:", "Show Trail:"
  and "Corpse Run:" under Guide Me (on unless unticked, shared through
  `UI/SharedChoices.lua`). The card and arrow looks those commits came
  with (`671a4fc`, `c3f783e`, `9015c91`, `9e47da4`) were not taken: Era
  keeps its own card and dial, and only the words and the ghost tint came.
- `0b23874` the arrow put away for good: its close
  gem (or TomTom's arrow cleared) cancels what it tracked, and a newer
  Blackthornes arrow puts it away (2026-12-06, as they are).
- Shared fixes (2026-12-06, the same in all five): `b16792e` notes pushed
  out are reused (`UI/Notice.lua`; its HouseKit part has nothing to fix on
  Era); `07b3699` an addon drawer that takes the minimap button keeps it
  (`UI/SharedMinimap.lua` FILE_VERSION 4, `SharedMinimap.TakenAway`);
  `e408e2f` vendor pop-ups show over the one window (`UI/SharedWindow.lua`
  FILE_VERSION 10, `SharedWindow.STRATA`, `Strata`, the vendor's `below`).
  Not taken: `bd73884` (a launcher needs another library), `564cda0` and
  `d12dbff` (built on Forever's newer window, which Era's has not caught up to).
- 2026-12-13 idea check catch-up: `c90803f` (price an item by the recipe
  that makes it, without Forever's cooldown parts), `e328331`, `0399d58`,
  `8ec6165` (Gold Goal with a blank realm), `c9fdaab`, `fa66472` (kept
  items off the Disenchanting bag list, with `QueueActions:ButlerKeeps`),
  `58c2cd0` (cash on delivery mail), `262aa5e`, `b87994a`, `118efa5`
  (Fishing on the Characters tab), `1a3a643` (Queue All on All Recipes),
  `e54c727` (Goblin Gold see-through button), `88e5a67` (Take Me There),
  and the shared minimap button (FILE_VERSION 5) and travel files
  (FILE_VERSION 9). Not taken: `9c2b3eb`, `9a4d653` (Classic's own
  disenchant reading; Forever's has the Salvager), `38b5ecd`, `e14d2dd`,
  `790947b`, `0848321` (built on Forever's newer price readings), `2ec21c0`,
  `a186ce1` (Forever's list sets), `e5006f3`, `906ee8d` (Forever's newer
  auction house window), `aa83eb2` (needs the Profit tab's newer stock
  cell) and `fef4769` (Forever's Enchanting window).
- 2026-12-26 idea check: `5fdc0ed` (an animation stopped mid step stays
  stopped), `d327a24` (a transmute is said ready once), `f67733d`
  (an item name saved in another language is read again) and the What's
  New font fix. Not taken: `4a5ab18`, `986e4e6`, `34dab64`, `da519d6`, `e6adb05`, `8211ff1`,
  `273cf58` (built on Forever's newer mail ledger), `02a2f4b`, `83c4235`,
  `d6080c8` (Forever's newer Profit tab), `70d0a55`, `550700b`, `99e2339`
  (Forever's newer craft pane, auction buys and vendor reading),
  `068dbd0`, `9bdae81`, `133bf93`, `7485c5b`, `f9b2484` (Forever's newer
  road plan), `0b34a19`, `b400b35` (needs the Enchant sheet),
  `64a9464`, `07d638b`, `c06b5c1` (need Forever's test game),
  `814c89c`, `674b480`, `0047d2b`, `4ef896c`, `e7c5ea9`, `dbd5098`,
  `19055dd`, `5095eadc`, `1208763` (built on Forever-only parts).
- 2027-01-01: `579ea39` (the goblin auction house's 15% cut) copied by
  hand. Classic reads which house is open itself (`Auctions:CurrentHouse`,
  by the auctioneer's side at AUCTION_HOUSE_SHOW), since it has none of
  Forever's neutral price code, and every sum asks `Util.AuctionCut()`.
  Sales heard in the mail keep the setting's cut (Classic has no auction
  tracker). Still not taken: `38b5ecd`, `e14d2dd` (goblin houses keeping
  their own prices).
- 2027-01-01: `38b5ecd` (goblin houses keep their own prices in
  `neutralPrices`, your side's filling in) and the Era part of `e14d2dd`
  (a scan cut short by closing a goblin house keeps its rows there:
  `Scanner.scanHouse`, `keepingHouse`). Forever's replicate snapshot parts
  of `e14d2dd` are left out, since Era scans through `Data/LegacyScan.lua`.
  Not taken: `dc68b72` (built on Forever's newer auction house).
- Idea check 2027-01-02 (built with no input, as the owner set it):
  `74ad234` (the bug check; Hide Sale Messages now uses the chat filter
  alone, as Forever does, since swapping a chat window's AddMessage
  tainted chat), `72684f0`, `079801e`, `cbbf74f`, `9ff1d84` (Sell Marked
  and Disenchant Next leave every copy Butler keeps, and tools; by hand),
  `f93095d`, `0f82f3b`, `4e4375d` (crafts marked Disenchant go to the
  disenchanter, alts' crafts kept out), `a0aecad` (Road to 300's cooldown
  stop), `4bbc140` (the Cooldowns page; an Era test of its own),
  `741a541` (Disenchant Value in purple) and `d858d5a` (one redraw when a
  fight ends). Not taken: `8760fa8` and `b0bb470` (number keeps, which Era
  doesn't have yet), `e6f2733`, `814e9bf`, `10c058d` (fixes to Forever's
  newer cooldown and writ code), `19f8047`, `0c4932d` (tools out of the
  bank need tool data from Era's own game tables), `b1cb981`, `d1dfd3a`,
  `14afc9b`, `c69c576` (a Sell row per random suffix) and `9fcc423`,
  `eb756d0`, `91d55df`, `0970cf0` (List This Many), both built on
  Forever's newer posting code, `e1dc4a9`, `f996617` (Forever's newer
  Profit pane), `e11b89b` (Forever's newer queue costing), `708a257`
  (Forever data).
