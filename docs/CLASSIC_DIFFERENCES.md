# Classic differences

Every place this Classic Era copy differs from Forever Tradeskills, and why.
Keep it short and current: a PR that adds a Classic-only change adds its
line here in the same breath. The port's plan and what is still to come are
in `docs/handoff/classic-port.md`.

## The catch-up rule

Every Forever catch-up checks this note first, before sorting commits into
"fits Era", "Forever only, skip" or "needs changes for Era".

- A Forever commit that touches nothing listed here comes over as it is.
- A Forever commit that touches only a file Classic leaves out of the TOC
  (below) is "Forever only, skip", unless it also changes how the readers
  that ask for it behave.
- A Forever commit that lands on something listed here is a clash. Show the
  owner both versions side by side and offer three choices:
  - **Keep Classic's:** skip the Forever change.
  - **Take Forever's:** only when it really replaces what Classic did.
  - **Blend them (the usual pick):** bring Forever's idea over on top of
    Classic's version. For example, a Forever fix to how a recipe is read
    from the modern profession window also goes into `Data/EraRecipes.lua`
    when Era reads the same thing.
- Whatever is picked, nothing below gets lost by accident. If a pick changes
  a line here, the same PR changes the note.

## What differs

### The TOC
- `## Interface: 11509`, what the owner's Era client reports. Forever is 16001.
- `## X-Curse-Project-ID: 1763353`, Tradeskills Classic's own project.
  Forever's 1710638 must never be here: `tools/check_release.py` refuses a
  tag that has it (tested in `tools/test_check_release.py`;
  `tools/test_era.lua` checks the Classic ID is there).
- The folder and TOC (`Blackthornes_TS`), saved data (`BlackthornesTSDB`,
  `BlackthornesTSCharDB`), the global and `/bts` are the same as Forever's,
  on purpose. Never rename them.
- `## Notes:` still ends "for WoW: Forever". New wording waits on the
  owner's OK.

### Forever data left out of the TOC (step 1)
The files stay in the repo so Forever changes merge cleanly; Era never
loads them, and every reader asks for them first.
- `Data/ForeverRecipes.lua`: Forever's own recipes, so the recipe book is
  Classic's alone (`Logic/RecipeBook.lua` says so in its notes).
- `Data/ForeverVendorSpots.lua`: Forever's vendor and trainer spots, so only
  spots seen in game lie over Classic's. `VendorPins:Known`
  (`Logic/VendorPins.lua`) reads `ns.FOREVER_VENDOR_SPOTS` and
  `ns.FOREVER_TRAINER_SPOTS` only when they are tables. Keep that guard in
  a blend.

### Forever features left out of the TOC (step 2)
- `Logic/Legacy.lua` (Master Chef and the other perks).
- Merchant's Favor and its Waylaid Crates: `Logic/MerchantsFavor.lua`,
  `Data/WaylaidCrates.lua`, `UI/DealsFavor.lua`, `UI/FavorsView.lua`.
- The Craftsman's Writs: `Logic/Writs.lua`, `Data/CraftsmansWrits.lua`,
  `UI/DealsWrits.lua`.
- With those gone, `UI/Tab_Deals.lua` registers the Favors and Writs tab
  only with the flips or one of its views, and `UI/Tab_Settings.lua` shows
  the "Crate Costs:" row only with `ns.MerchantsFavor`. The drawer's Favors
  switch never shows. Saved settings for them (`favorGoal`, `writGoal`,
  `merchantsFavor`) stay in the save, unread.
- A Forever change to any of these features is "Forever only, skip"; one to
  the tab or Settings row around them is a clash to blend, keeping the guard.

### Sending data to Blackthornes goes to Era characters
- `Logic/Contribute.lua` is in the TOC again (2026-10-26). Its
  `RECIPIENTS` names the owner's own Era characters as Name-Realm, never
  Forever's. Keep this list on a catch-up.
- Era characters have no last name and a whisper only reaches its own
  realm, so `Contribute:Recipients()` keeps only names on the realm of the
  character playing (`RealmKey`, `MyRealm`; none when the realm can't be
  read), and `Receiving()` needs no space in the name. The About page's
  tick box shows only while someone is named (`UI/Tab_Settings.lua`), so
  players on other realms don't see it.
- `Contribute.REGIONS` is only `[1]`; Forever's test client region 110 is gone.
- Tested in `tools/test_contribute.lua` and `tools/test_era.lua`.

### Profession windows, the Era way (step 3a)
- `Data/EraRecipes.lua` (new here) reads the old profession window
  (`GetTradeSkillInfo` and friends), Enchanting's own Craft window
  (`GetCraftInfo` and friends; Beast Training skipped) and the skill list
  (`GetSkillLineInfo`) into the same records Forever's harvest makes, with
  Classic's skill lines. A recipe is kept by its spell ID: the recipe link,
  else Classic's book by what it makes, then by name. A German client knows
  its professions by a spell each teaches (`PROFESSION_SPELLS`).
- `Data/Recipes.lua` hands over to it only when the modern calls are
  missing: `ClientProfessionNames`, `Recipes:GetProfessions`,
  `ReadProfessionLines`, `Recipes:HarvestSignature` and `Recipes:Harvest`
  each have a small `ns.EraRecipes` branch at the top.
  `SkillUp:ReadSkillLevels` (`Logic/SkillUp.lua`) likewise. A Forever change
  to these functions is a clash to blend: keep the Era branch, and ask
  whether the same change belongs in `EraRecipes`.
- Tested in `tools/test_eraharvest.lua`. Known gaps: a heading the player
  folded, or the window's filters, hide those recipes until they show;
  Herbalism is known by name on an English client only.

### Crafting from the old windows (step 3b)
- Era has no `C_TradeSkillUI.CraftRecipe`, so Craft raised "attempt to call
  a nil value". `Crafting:Start` (`Logic/Crafting.lua`) hands over to
  `EraRecipes:Craft` when `Crafting.EraWindows()` says the client is
  legacy: `DoTradeSkill(index, count)` in the old window, `DoCraft(index)`
  (one a click) in Enchanting's. The index comes from
  `EraRecipes:OpenLines` (the window's lines matched to this character's
  recipes by name, laid out again when the window or the recipe count
  moves) and is checked by name again right before the call. A recipe a
  folded heading or a filter hides says "cannot craft that".
- `DoCraft` is the game's own: from addon code, even on a click, it is
  blocked ("only available to the Blizzard UI", 2026-10-29). So an enchant
  is only picked in the Enchanting window (`EraRecipes:SelectCraftLine`),
  and `UI/SecureCraft.lua` lays an invisible secure button over our Craft
  buttons (Queue tab, Level Up, the craft pane) while the mouse is on one
  whose craft is an enchant. Its PreClick calls `Crafting:Start(id, n,
  true)`, then its macro, `/click CraftCreateButton`, presses the window's
  Create button. `Crafting:Start` refuses an enchant without that third
  argument, and Butler's Craft opens the Queue tab for one.
- `Crafting.isTradeSkillOpen` also follows Enchanting's window
  (`CRAFT_SHOW`/`CRAFT_CLOSE`), so the two can be open at once.
  `CraftPanel:GetOpenRecipeIDs` answers `EraRecipes:OpenRecipeIDs` (every
  recipe this character knows in the open windows' professions; nothing
  for Beast Training). `Crafting:Stop` falls back to
  `StopTradeSkillRepeat`, and `IsStillCrafting` counts a run with crafts
  left (`GetTradeskillRepeatCount`) as going for `REPEAT_GAP` seconds
  after a cast. A Forever change to these is a clash to blend. No new
  words. Tested in `tools/test_eracraft.lua`.

### The old auction house
- Era has no `C_AuctionHouse`. `Core/Compat.lua` already reports
  `auction.mode = "legacy"`, and `Logic/Posting.lua` already has an old
  `StartAuction` way to post. Buying, your auctions and the drawer's
  views are still modern only (step 4 of the plan): until a part is done
  its button stays hidden on Era rather than raising.
- The price check before a listing works on Era (2026-10-25): with
  `auction.mode` "legacy", `Scanner:ScanItem` hands over to
  `LegacyScan:ScanItem`, which searches the item by its exact name, reads
  up to `ITEM_PAGES` pages inside `ITEM_BUDGET` seconds and settles through
  `Scanner:FinishItemScan`, as Forever's search does. A scan holding the
  list, or the player's own search, makes it give way. Era's item auctions
  take copper, so `Util.SilverOnly()` is false there and `RoundToSilver`,
  `CeilToSilver` and `IsWholeSilver` only make a price whole. A Forever
  change to either is a clash to blend. Tested in
  `tools/test_legacyscan.lua`.
- Listing works on Era (2026-10-25, the owner: Yes on the box did
  nothing): `Posting:Post` lists through `LegacyStart` (the bag slot into
  the auction slot, then `PostAuction` with the stack's price as bid and
  buyout, one stack a click; never `StartAuction` while `PostAuction` is
  there, since Era refuses the old name with the game's "This addon has been
  disabled" box, seen the same day) when `Posting.IsLegacy()`; `GetSellInfo` asks
  no item location there. List Next's first click checks the Sell list one
  item at a time (`Posting:CheckAllLegacy`, each search by name, at most
  `LEGACY_CHECK_WAIT` seconds each, said once when done), so the clicks and
  wheel turns after it list with no box; while it runs a click waits
  (`Posting:CheckingAll`). Your auctions are read from Era's own list
  (`Auctions.LegacyOwnedInfo`, `GetNumAuctionItems("owner")`,
  `AUCTION_OWNED_LIST_UPDATE`), so a listing is confirmed. A stack is
  never put in the auction slot and listed in the same click: Era answers
  "Internal auction error" (seen the same day). `Posting:PrepareNext` puts
  the next stack in ahead (after the price check and a second after each
  listing), and a click lists only once the slot has taken it
  (`NEW_AUCTION_UPDATE`, else `HELD_SETTLE` seconds); a stack not yet in
  goes in and the click says "ready to list". Since 2026-10-26 (the
  owner: every listing took two presses) `Posting:PrepareFor` also puts
  it in when the Sell list draws (`PostPanel:UpdateListAll`, next frame)
  and as the mouse goes over List Next or a row's List, so a press lists
  at once; it leaves a fight, the cursor, an item put in by hand and a
  Yes/No box for another item alone. Since 2026-10-29 (the owner: posting
  felt clunky, hovering swapped stacks) a stack already in the slot is
  never swapped by a hover or a redraw, only by a click on another row,
  and the slot emptying after a listing (`NEW_AUCTION_UPDATE`) puts the
  next stack in at once. While a listing goes in and the next stack
  settles (`Posting:Settling`, at most `SETTLE_WAIT` seconds), List Next
  and the rows' List buttons go grey (`PostPanel.Grey`, from
  `PostPanel:UpdateWaitLabels`) and a press or wheel notch does nothing,
  so the first one once ready lists (`AuctionWheel:List`). Tested in
  `tools/test_legacypost.lua` and `tools/test_auctionwheel.lua`.
- The AH buttons search on Era (2026-10-27, the owner: the AH search
  button did nothing, "the auction house stayed busy" in chat):
  `UI:SearchAuctionHouse` hands a "legacy" client to `LegacyScan:Browse`,
  which sends `QueryAuctionItems` by the item's name, page one, once the
  game takes a query, so the results land in the game's own Browse list.
  It never touches the game's frames. Forever's `SendBrowseQuery` path is
  left as it was. Tested in `tools/test_legacyscan.lua`.
- Scan works on Era (2026-10-25, the owner picked "full scan, page scan
  backup"): `Data/LegacyScan.lua` asks for the quick full scan
  (`QueryAuctionItems` with getAll) when `CanSendAuctionQuery` says it is
  free, else reads page by page, 50 rows a page, each page sent only when
  the game takes a query. `Scanner:StartFullScan` hands over to it when
  `auction.mode` is "legacy", and the rows go through
  `Scanner:ReadReplicateResults` (now with a `source`), a few a frame, into
  the same prices. The player's own search mid-scan is caught by a
  post-hook on `QueryAuctionItems`: a page is asked again, and nothing is
  marked sold out. No new words. Tested in `tools/test_legacyscan.lua`.
- Buying the queue's materials works on Era (the owner said build it,
  2026-10-27). Era sells whole stacks, each at its own price, so a click
  on a row of the drawer's Buy view (or its Search) opens a plan at the
  foot of the list (`UI/LegacyBuyView.lua`): `Logic/LegacyBuy.lua` reads
  every page of the item by its exact name and `LegacyBuy.Plan` picks the
  cheapest stacks that cover the need, at most a quarter over it
  (`EXTRA`; with nothing inside that, the least extra there is), leaving
  out the player's own and any over half again the usual price
  (`TOO_DEAR`). The gold button buys one stack a click
  (`PlaceAuctionBid` at its buyout, the row read again first); a stack
  gone or moved is looked for again and the plan redone. `AHBuys` counts
  Era buys from a post-hook on `PlaceAuctionBid`, so they are looked for
  in the mailbox. Forever's Buy view is untouched. Tested in
  `tools/test_legacybuy.lua`.
- The Disenchanting tab buys on Era too (the owner said build it,
  2026-10-30): a deal's detail pane has a gold Buy button beside a plain
  Search the auction house. It opens the same plan with `source =
  "disenchant"` (the drawer's view leaves it alone), `maxEach` at the
  deal's net disenchant value less a copper and `more`, so each click buys
  the cheapest copy still under that and plans one more, until "No Deals
  Left". Each click calls `DisenchantBuys:Intend`, so every buy is marked
  bought to disenchant. It searches by name alone (not the exact name),
  so gear with a random suffix ("of Strength") is found; rows are kept by
  item ID. Forever keeps only the search. Tested in
  `tools/test_legacybuy.lua`.
- Era fills in a seller's name a moment after the row (bug pass,
  2026-10-27). The buy plan and the price check read a page once more when
  a row of the item has no seller yet, so your own stacks are known as
  yours, and the plan's `Same` counts a name missing on either side as no
  mismatch. Short of gold, Buy bids nothing and says "not enough gold on
  you". After three looks that can't find the next stack, the button stays
  pressable and a press looks again from the start (`state.stuck`). A long
  name on a stack row drops a size and wraps (`Theme.SetRowName`). Tested
  in `tools/test_legacybuy.lua` and `tools/test_legacyscan.lua`.

### Tests
- `tools/test_era.lua` checks the TOC and loads every file it lists, then
  logs in, with no sister addon and no `C_AuctionHouse` (a loose client of
  its own, since this repo has no shared one).

### Notes and docs
- `CLAUDE.md` opens with "This repo is the Classic Era copy".
- `README.md` names the Classic CurseForge project.
- `docs/handoff/classic-port.md` is the plan.

### Discord release posts
- `tools/announce_discord.py` and `tools/post_general.py` start both
  posts with "Classic Era: " (their `GAME`), where Forever's start with
  "Forever: ", so the two games' releases read apart. A catch-up that
  touches these tools keeps Classic's word. Tested in
  `tools/test_announce_discord.py` and `tools/test_post_general.py`.

### No Forever words for players
- The owner asked (2026-10-24) for no "Forever" a player can see. A recipe
  marked `forever` gets no "New on Forever" line in `RecipeBook:LearnFrom`
  (none ships on Era, but one could come from a catch-up). A catch-up that
  brings the lines back keeps Classic's. Tested in
  `tools/test_foreverrecipes.lua`. The TOC's Notes line ends "keeps a
  craft queue." with no "for WoW: Forever".
- The About thank-you (`About.THANKS`) has no "WoW Forever is almost here"
  paragraph (the owner, 2026-10-24). `UI/About.lua` is shared with Forever;
  a catch-up that brings the paragraph back keeps Classic's.

- A vendor's list is read with `GetMerchantItemInfo` when the client has
  no `C_MerchantFrame.GetItemInfo` (Era), laid into the same shape
  (`Vendor.MerchantItemInfo` in `Data/Vendor.lua`), so the Buy materials
  run and Butler's Buy button work at Era's vendors. A catch-up that brings
  `Vendor:Scan` back keeps the fallback. Tested in
  `tools/test_eramerchant.lua`.

- One-word names (the owner, 2026-10-25): Era characters have one name.
  The mail panel no longer asks for a last name, the account link hint
  asks for names only, and a record without a GUID reads "older record".

- Friends (the owner, 2026-10-25; Classic only): "Friends:" on the Sharing
  page (`friendNames`, never rename it). A friend's recipes come by whisper
  (`GuildCrafters:HelloFriends`, `WhoCanMakeFriends`) and show as "Friends
  who can make it:" on the Profit tab; nothing of theirs is saved. A name
  there is never an account link partner, and copies it sent before are
  moved to `friendCopies[guid]` (`AccountLink:SetAsideFriends`, never
  rename it), out of the Characters list but not deleted. Tested in
  `tools/test_friends.lua`.

- Arrow Size (from Forever, 2026-10-28): Forever's choices are 50%, 75% and
  100%, 100% usual. Era's arrow already stood at 65%, so here the choices
  are 50%, 65% and 100%, and 65% is the usual size that saves nothing
  (`ArrowUI.USUAL`). A catch-up keeps that.

- Ask Before Listing (from Forever, 2026-10-28): Forever's box is off
  unless ticked and "Fast listing" no longer matters to it. Era keeps #47
  too: with "Fast listing" unticked the box still comes back
  (`Posting:AsksFirst`), and a checked price says "ready to list" with the
  stack put in Era's auction slot, so the next click lists.

## Not yet done
- Steps 4 (the auction house), 5 (the probe in Era) and
  6 (data from Era's tables, such as recipe skills in `Data/LearnSpots.lua`)
  in `docs/handoff/classic-port.md`. Each adds its line here.
- Calls to the other Blackthornes addons stay in a pcall, and Tradeskills
  works alone.
- Not yet seen in an Era client. Client calls are read in a pcall.
- Profession names in the Level Up and Profit menus: Era has no call that
  names a skill line by ID, so `EraRecipes:LineName` gives the client's own
  word (the spell the profession teaches, else the skill list), then the
  book's English name.

### No Forever zones in the map list

Forever added its own zones (Mount Hyjal, Zephras Isle, Riverglades,
Shen'dralas) to `Waypoints.ZONE_MAPS` with its marker fix (2026-10-29).
Era has none of them, so Classic's list stays as it was. A catch-up that
adds them again leaves them out.

### Potential Sale Total

The owner renamed the drawer's counter "Potential Sale Total:" and took
out the line under the number (2026-10-29). Only the label and the number
show; what is still on the Sell list is on the hover. A catch-up that
brings Forever's "Sale Total:" or its "of X" / "all listed" line back
leaves them out.

### Disenchant results on tooltips

Classic only (a player asked, the owner said build it, 2026-10-29): on a
character that knows Disenchant, an item's tooltip lists each thing it can
break into, its count and its chance, under "Disenchant value"
(`ItemTooltip:AddDisenchantResults`, from `Disenchant:GetOutcomes`, the
same chances as the Disenchanting tab). "Disenchant Results on Tooltips:"
on the Look page, Off, Shift or Always, Shift unless picked
(`tooltipDisenchantResults`, `tooltipDisenchantShift`; never rename
them). Tested in `tools/test_disenchantresults.lua`. A catch-up keeps it.

### The craft pane beside Enchanting

Classic only (the owner said build it, 2026-10-29): Era's Enchanting has a
window of its own (`CraftFrame`, `CRAFT_SHOW`/`CRAFT_CLOSE`), so the craft
pane opens beside it too. With both windows open it docks to the one opened
last, and moves to the other when that one closes (`CraftPanel:WindowShown`,
`WindowClosed`, `eraOpen`, `eraLast`; `FindTradeSkillFrame` answers only an
open window on Era). Tested in `tools/test_enchantpane.lua`. A catch-up
keeps it.

### Buy plans one after another

Classic only (the owner said build it, 2026-10-29): once Era's buy plan
is done, its gold button reads "Next: NAME" and opens the next Buy line
still to buy (`PostPanel:NextBuyLine`, `LegacyBuyView.nextLine`). With the
drawer up, the AH buttons on the Queue panel, the Gather tab and the Lists
open that item's plan on Buy (`UI:SearchOrPlan`, `PostPanel:OpenBuyPlan`)
instead of a Browse search, and the search buttons' hover is "Searches the
auction house." (`PostPanel.SearchTip`). Tested in
`tools/test_buyplannext.lua`. A catch-up keeps it.
### Cancel in the drawer's Auctions view

Classic only (the owner said try it, 2026-10-29): Era has no
`C_AuctionHouse.CancelAuction`, so Cancel and Cancel next use the game's
own `CancelAuction(index)`. Era gives no auction ID, so each auction is kept
by item, count, buyout and which of those it is (`Auctions.LegacyKey`), and
the list is read again right before each cancel (`Auctions.LegacyIndexOf`).
If the game turns a cancel down (an error, `ADDON_ACTION_BLOCKED`, or two
that never went), the Cancel buttons and their note go for the session
(`MyAuctions:CanEverCancel`, `legacyBlocked`). Check Places is never shown
on Era (`CanEverCheckPlaces`). The undercut list stays. Tested in
`tools/test_eracancel.lua`. A catch-up keeps it.


### Tabs over Profit, Level Up and Characters

Classic only (the owner said build it, 2026-10-29): the views on Profit,
Level Up and Characters switch with the same tab strip as Sales and
Disenchanting (`Widgets.CreateTabStrip` in `RecipeBookView.WithSwitch` and
`Tab_Characters`' `BuildSwitch`), not small underlined words. The views sit
a little lower to make room (`SWITCH_HEIGHT`, `VIEW_DROP`). A catch-up
keeps it.


## Small lines moved to hovers

The owner said build it (2026-10-29, from the UI review): no extra line
under a label unless it is truly needed. The header no longer shows the
version (it stays on the About page); why a scan can't start shows for
`SCAN_HINT_SHOWS` (8) seconds after a click on Scan, then goes. The Profit
and Level Up hint lines under the lists are gone: what a click does is on
each row's hover. The LEARN NEXT heading's note is that heading's hover,
and Characters' "Click a heading to sort" is each heading's hover. No new
words. Tested in `tools/test_windowsize.lua`.


## No more "..."

The owner said build it (2026-10-29, from the UI review): a line that ran
long ended in "...". Now it is put on whole (`Theme.FitWhole`: its own
size, then a smaller one, then wrapped), and what holds it grows to fit.
The Disenchanting count line wraps upward and the list's foot rises
(`SetCount`). Your Time's ways and materials grow
(`YourTimeView.FitMaterial`). A Shuffles row's chain and a Lists row's
line under the name wrap and the row grows (`Theme.SetRowLine`, listed in
`row.needLabels`, which the scroll list reads beside the name). A step's
worth on Shuffles wraps short of its change. The Bank view's names and
lines, the mail report's name and time and the Lists box's hint shrink or
wrap. Nothing is cut and no words changed. Tested in
`tools/test_fitwhole.lua`.

## Recipes to Learn on Level Up

The owner approved the words (2026-10-29, from the UI review): the Level
Up tab's whole book of recipes to learn was called "Learn Next", the same
as the tick box that adds a LEARN NEXT section under Next Point. The view
is now "Recipes to Learn", as on Profit; the tick box, its section and
`levelUpLearnNext` keep their names.

## The Gather tab's footer on one line

The owner approved the words (2026-10-29, from the UI review): the footer
under the Gather list was six lines. It is one now, label and value only:
"Vendor:", "Auction House:" and "Total:". How many are still needed, what
the cheaper source saves and the materials with no price are on the
total's hover (`GatherTab.TotalLines`), with an amber mark beside the
total while any lack a price. The list gets the room back. The menu's
"Sort: Cost" and "Sort: Name" are gone, since the headings sort; grouping
by where to buy is a tick box, ticked at first, and unticked the list goes
by cost. Nothing is saved for either. Tested in
`tools/test_gatherfooter.lua`.

### Tooltips page in Settings

The owner said build it (2026-10-29, from the Tradeskills UI review): every
line Tradeskills adds to a tooltip (value in the profession window, value on
tooltips, sales details, price trend, recipe value, enchant costs,
disenchant results, crate costs) moved off the Look page to a page of its
own, TOOLTIPS, after Look. The settings keep their saved keys, so nothing a
player picked changes. The switch along the top measures the room left of
"Find a setting" and steps its gaps and text size down to fit
(`LayoutSwitch`, `SwitchRoom`). Tested in `tools/test_uifit.lua`. Not yet
seen in game.

## The house look (2026-10-29)

- Brought over from Forever's "One look across the five addons". The game
  calls it uses (`CreateFrame`, `C_Timer.After`, `GetTime`, `CreateColor`,
  `GetCursorPosition`, `InCombatLockdown`, `SecureActionButtonTemplate`,
  the usual frame methods) are all in Era, so nothing needed a fallback.
- The Profit and Level Up switches keep Classic's real tabs, Settings keeps
  its TOOLTIPS page (so LOOK's hover is "Columns, the arrow and Goblin
  Gold"), and the header keeps no version line.
- The auction drawer's view tabs are Sell, Buy, Lists and Auctions; there
  is no Merchant's Favor, so Favors never shows.

## The one window

- `UI/SharedWindow.lua` is Classic's own (2026-10-30); Forever has no copy
  yet. "One Window:" is on unless unticked (2026-10-30). At the auction
  house only Tradeskills shows in it.
- Tradeskills' window and its Settings tab move into it when ticked
  (`TSTabs.host`, `Route`, `Closed` at the end of `UI/Main.lua`);
  Forever's Main.lua has none of it.
- Docking beside the auction house, mailbox, vendor and trainer (2026-10-30) is in the
  shared file, so Forever has none of it either.
- At the auction house the one window shows the Auction House tab with
  the sell drawer inside it, narrows and keeps only the tabs Forever's
  auction row has, in Forever's order: Auction House, Prices, Profit,
  Queue, Disenchanting and Settings (`UI.AUCTION_TABS`; Forever's Favors
  and Writs is left out, Era has no Merchant's Favor). `strip:ShowOnly`
  keeps that order, and a remembered tab outside the row no longer brings
  every tab back (2026-10-31). `TSTabs:DockAgain` docks it half a second
  after the visit starts, since the game's auction window shows late on
  the first visit and the one window was left over it. Forever's drawer
  always hangs beside the auction window.
- After a search in the game's auction window, the drawer shows a gold row
  with the item and its Auction value from your scans, or "not scanned
  yet" (`UI/SearchedPrice.lua`, `PostPanel:PlaceSearched`). Era only: it
  reads Era's browse box and list. Forever has no such row.
- A List click on a stack Tradeskills would refuse (under a vendor's
  price, far under its usual price, or under what it cost to make) brings
  up the List It or Skip box with the reason, and List It lists it anyway
  (`Posting:RefusalOf`, `AskAnyway`, `Post`'s `anyway`; the next click at
  that price for 60 s lists straight off, for Era's two presses). List
  Next still passes such stacks by. The box is Retail's idea (68e8dbc),
  widened to every refusal (2026-10-31). Forever's "Bypass Disallowed
  Postings:" tick box came over too (34b9a6a, 2026-11-02) as "List
  Anyway:" (`postAnyway`, off unless ticked): ticked, nothing is held back
  or asked about (`RefusesEarly` returns before `AskAnyway`, and `Post`'s
  `anyway` is the box's List It or the tick box).

## Forever catch-up of 2026-11-15

- Buy Sets (`695619e`) is not here: it buys through the modern auction
  house (`C_AuctionHouse`), which Era lacks.
- Ignore Deposit (`3671228`) is not here: it sits on Forever's deposit
  rework, which Classic never took.
- The account link's craft queue, sales, lists and prices sit beside
  Classic's Friends box; friends still only show on the Profit tab's
  "Friends who can make it:" line. Share Craft Queue and Share Sales are
  off unless ticked.
- Profit by method has no "uncounted" count on Classic, so its rows and
  profession rows leave it out.
- Settings has no Enchant Window row (Classic has no enchant window);
  "Disenchant Results:" sits under its own DISENCHANT heading on the Look
  page.

## The way there card keeps Era's look

Forever's newer travel steps came over (2026-12-06), but Era keeps its
older card with a row a step and its own dial. A step's "around" line
(Walk Around Danger) goes under the step you are on, a teleport reads like
the Hearthstone, and the arrow turns pale blue on a corpse run. Forever's
walked borders (`Data/TravelPaths.lua`) came too; all six are in zones Era
shares.
