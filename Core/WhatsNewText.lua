-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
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
    { version = "0.12.0", lines = {
        "Post at Minimum Profit keeps listings above a profit you pick.",
        "Minimums by Profession sets a lowest price for each profession.",
        "A recipe wishlist keeps the recipes you want to learn.",
        "Item tooltips say what an item is used in.",
        "Road to 300 has Stop At, Fewest Materials and Skip on each step.",
        "The queue can be sorted.",
        "The Sell list has a Price History button.",
    } },
}
