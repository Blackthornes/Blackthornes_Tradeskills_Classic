-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "0.12.0", lines = {
        "Post at Minimum Profit keeps listings above a profit you pick.",
        "Minimums by Profession sets a lowest price for each profession.",
        "A recipe wishlist keeps the recipes you want to learn.",
        "Item tooltips say what an item is used in.",
        "Road to 300 has Stop At, Fewest Materials and Skip on each step.",
        "The queue can be sorted.",
        "The Sell list has a Price History button.",
    } },
    { version = "0.10.0", lines = {
        "The auction house tabs now match the other Blackthornes add-ons.",
        "Search All now opens the buy plan for the first item.",
        "Item icons now have a ring and a name colour that match their quality.",
        "Stack counts show on the corner of item icons.",
        "Items show a small mark and colour for what to do with them.",
        "The sell list shows each price in gold, silver and copper coins.",
    } },
    { version = "0.9.0", lines = {
        "All your Blackthornes add-ons now open in one window, with a button for each add-on down the side.",
        "The window moves beside the auction house, mailbox, vendor and trainer when you open them.",
        "The auction house now shows the price of the item you searched for.",
    } },
}
