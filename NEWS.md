# News

What each release says in the Discord server's #general channel: a few
short bullets per version, in plain words for players, saying what they'll
notice, then one line thanking, by their Discord name, everyone whose
feedback or report led to the changes (each name once; no line when nobody
asked). Each release PR writes the new version's section here next to its
CHANGELOG.md section, and after the upload `tools/post_general.py` posts it
under a line with the addon's name and version that points players to
#announcements for the full list. No link or addon card goes with it. This
is the only report that names players. A version with no section here posts
nothing in #general.
This file does not ship in the addon, but its newest sections do, without
the thanks line: `python tools/make_whatsnew.py` writes them into
Core/WhatsNewText.lua for the in-game What's New window. Run it after
writing a section; the release check refuses a tag while it is behind.

The window shows new features only. Write a section's features first, then
a "Fixes and changes:" line with the fixes and other changes under it: those
go to Discord but stay out of the window, and a section of only fixes puts
nothing in it. Say what each feature does in a few plain words, the way you'd
tell a friend: no hype, no questions to the reader, no exclamation marks
outside the thanks line, no dashes as punctuation, no "now you can". The
tool prints a note for a shipped line that reads like an advert.

## 0.17.0

- The Characters tab has a Cooldowns page with every character's craft cooldowns.
- Road to 300 can stop at the skill a cooldown craft needs.
- Crafts you mark Disenchant can go in the mail to your disenchanter.

Fixes and changes:
- Various bug fixes.

## 0.16.0

- Goblin auction houses keep their own prices.

## 0.15.2

- Goblin auction houses now count their bigger cut.

## 0.15.1

Fixes and changes:
- Various bug fixes.

## 0.15.0

- Disenchant results can show on the tooltip on every character.
- Farmed sales are split into Skinning, Mining and Herbalism.
- Click an item's icon in the auction drawer to see its price history.

Fixes and changes:
- Various bug fixes.

## 0.14.0

- The Characters tab shows Fishing.
- All Recipes has Queue All.
- Goblin Gold has a see-through button.

Fixes and changes:
- Various bug fixes.

## 0.13.1

- Bought and Broken lists what you bought to disenchant and what it gave.
- The Sell list shows each listing's deposit.
- Profit numbers show in green or red.
- Smelting ore for bars is part of the plan.
- The way there walks around zones too high for you.
- The way there leads a ghost back to its body.

Fixes and changes:
- Various bug fixes.

## 0.12.0

- Post at Minimum Profit keeps listings above a profit you pick.
- Minimums by Profession sets a lowest price for each profession.
- A recipe wishlist keeps the recipes you want to learn.
- Item tooltips say what an item is used in.
- Road to 300 has Stop At, Fewest Materials and Skip on each step.
- The queue can be sorted.
- The Sell list has a Price History button.

Fixes and changes:
- Various bug fixes.

0.11.0

- Road to 300 now covers Cooking, First Aid and Fishing.
- The Sales tab has a By Item view.
- The Sell list can hide items.
- Item tooltips show what you paid.
- Export and Import Prices.
- Mute All Sounds quiets every Blackthornes sound at once.
- Windows remember where you drag them.

Fixes and changes:
- Various bug fixes.

## 0.10.4

Fixes and changes:
- Various bug fixes.

## 0.10.3

Fixes and changes:
- Various bug fixes.

## 0.10.2

Fixes and changes:
- Various bug fixes.

## 0.10.1

Fixes and changes:
- Various bug fixes.

## 0.10.0

- The auction house tabs now match the other Blackthornes add-ons.
- Search All now opens the buy plan for the first item.
- Item icons now have a ring and a name colour that match their quality.
- Stack counts show on the corner of item icons.
- Items show a small mark and colour for what to do with them.
- The sell list shows each price in gold, silver and copper coins.

Fixes and changes:
- Various bug fixes.

## 0.9.0

- All your Blackthornes add-ons now open in one window, with a button for each add-on down the side.
- The window moves beside the auction house, mailbox, vendor and trainer when you open them.
- The auction house now shows the price of the item you searched for.

Fixes and changes:
- Various bug fixes.

## 0.8.0

- Every window has a new look that matches the other Blackthornes add-ons.
- The Disenchanting tab now has a Buy button for gear deals.

Fixes and changes:
- Various bug fixes.

## 0.7.0

- The auction house now shows a Potential Sale Total that counts up as you list.
- Enchanters now see disenchant results and chances on item tooltips.
- The minimap button has a new Blackthornes badge.
- Show the way now puts a gold marker on your map.

Fixes and changes:
- Various bug fixes.

## 0.6.0

- The Road to 300 now counts what your other characters carry.
- One minimap button now opens all your Blackthornes add-ons.

## 0.5.0

- The Profit tab now has a Shuffles view.
- The auction house now shows a Sale Total counter.
- You can set the highest price you will sell for.

Fixes and changes:
- Various bug fixes.

## 0.4.0

- The Road to 300 and Learn Next now send you to the closest trainer.
- The Road to 300 lets you pick recipes by lowest cost or real cost.

Fixes and changes:
- Various bug fixes.

## 0.3.1

Fixes and changes:
- Various bug fixes.

## 0.3.0

- The auction house List button now lists in one press.
- The auction house Buy button buys your queue's materials stack by stack.
- Item tooltips show what a vendor sells the item for.

Fixes and changes:
- Various bug fixes.

## 0.2.1

Fixes and changes:
- Various bug fixes.

## 0.2.0

- The Road to 300 now tells you when you need to buy a recipe.

Fixes and changes:
- Various bug fixes.

## 0.1.2

Fixes and changes:
- Listing at the auction house no longer stops with an auction error.

## 0.1.1

Fixes and changes:
- Listing items at the auction house works now.

Thanks for trying it on Era.

## 0.1.0

- Tradeskills is here for Classic Era. Level Up shows the cheapest craft for your next skill point.
- Road to 300 lays out every step to 300 and what it costs.
- Learn Next shows which recipes to learn and where to find the trainer.
- The craft queue adds up your materials, and the Craft button crafts with one click.
- Scan the auction house for prices.

Thanks for trying it on Era.
