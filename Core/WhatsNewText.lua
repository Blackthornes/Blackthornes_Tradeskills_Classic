-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "0.17.0", lines = {
        "The Characters tab has a Cooldowns page with every character's craft cooldowns.",
        "Road to 300 can stop at the skill a cooldown craft needs.",
        "Crafts you mark Disenchant can go in the mail to your disenchanter.",
    } },
    { version = "0.16.0", lines = {
        "Goblin auction houses keep their own prices.",
    } },
    { version = "0.15.2", lines = {
        "Goblin auction houses now count their bigger cut.",
    } },
}
