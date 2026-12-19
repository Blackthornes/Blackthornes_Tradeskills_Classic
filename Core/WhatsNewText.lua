-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "0.15.0", lines = {
        "Disenchant results can show on the tooltip on every character.",
        "Farmed sales are split into Skinning, Mining and Herbalism.",
        "Click an item's icon in the auction drawer to see its price history.",
    } },
    { version = "0.14.0", lines = {
        "The Characters tab shows Fishing.",
        "All Recipes has Queue All.",
        "Goblin Gold has a see-through button.",
    } },
    { version = "0.13.1", lines = {
        "Bought and Broken lists what you bought to disenchant and what it gave.",
        "The Sell list shows each listing's deposit.",
        "Profit numbers show in green or red.",
        "Smelting ore for bars is part of the plan.",
        "The way there walks around zones too high for you.",
        "The way there leads a ghost back to its body.",
    } },
}
