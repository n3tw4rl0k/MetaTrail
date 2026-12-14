local _, addon = ...

-- NPC IDs are stable across locales. Source lists combine QuestieDB's Forever
-- item data with Forever loot reports, including the bag rather than the pet
-- item for the Oozeling: https://www.wowhead.com/forever/item=20768/oozing-bag
addon.farmPets = {
    {
        name = "Disgusting Oozeling", item = 20769, lootItem = 20768, container = "Oozing Bag",
        guide = "Loot and open Oozing Bags. Classic data estimates about 2% per opened bag. Locations combine Classic records and Forever reports.\n\n"
            .. "Felwood: follow the polluted pools and river near Bloodvenom Falls for Tainted Ooze, Vile Ooze and the rare The Ongar.\n"
            .. "Western Plaguelands: search The Weeping Cave for Vile Slime, Devouring Ooze and Large Vile Slime.\n"
            .. "Eastern Plaguelands: look in the plague scars for Living Decay and Rotting Sludge.\n"
            .. "Un'Goro Crater: look for Glutinous and Primal Oozes. Cloned Oozes split from Primal Oozes. Gargantuan Oozes form during the ooze-merging quest.\n"
            .. "Mount Hyjal: look for Noxious Slimes in the southern fel pools, including Felblood Scar.\n"
            .. "Ruins of Ahn'Qiraj: Flesh Hunters are elite raid mobs. The Silithus pin marks the raid entrance.",
        sources = {
            [1806] = "Vile Slime", [1808] = "Devouring Ooze", [12387] = "Large Vile Slime",
            [6557] = "Primal Ooze", [6559] = "Glutinous Ooze", [9477] = "Cloned Ooze", [9621] = "Gargantuan Ooze",
            [7092] = "Tainted Ooze", [7093] = "Vile Ooze", [14345] = "The Ongar",
            [8606] = "Living Decay", [8607] = "Rotting Sludge", [15335] = "Flesh Hunter", [243509] = "Noxious Slime",
        },
        notes = {
            [9477] = "Can split from a Primal Ooze.",
            [9621] = "Use Encased Corrupt Ooze on a Primal Ooze during Melding of Influences (Classic source).",
            [14345] = "Rare ooze near Bloodvenom Falls.",
            [243509] = "Search the green pools along Felblood Scar and farther east.",
        },
        -- Additional reported Hyjal locations: Zephras (243509), Forever Drop Rate
        -- (243509), WoW Forever Atlas (243509) and A Prolific Source (eastern pools).
        sightings = { [243509] = { area = 616, {39.4, 78.84}, {42.7, 81.1}, {47.8, 82.3}, {63, 75} } },
    },
    {
        name = "Dark Whelpling", item = 10822,
        guide = "Badlands: hunt Scalding Whelps in the eastern ravine.\nDustwallow Marsh: hunt Searing Whelps in the southern marsh.",
        sources = { [2725] = "Scalding Whelp", [4324] = "Searing Whelp" },
    },
    {
        name = "Tiny Crimson Whelpling", item = 8499,
        guide = "Wetlands: search the eastern part of the zone for Red, Crimson and Flamesnorting Whelps.",
        sources = { [1042] = "Red Whelp", [1069] = "Crimson Whelp", [1044] = "Flamesnorting Whelp" },
    },
    {
        name = "Tiny Emerald Whelpling", item = 8498,
        guide = "Swamp of Sorrows: hunt Dreaming Whelps around the pools in the southwest, near 15, 62.",
        sources = { [741] = "Dreaming Whelp" },
    },
    {
        name = "Tiny Azure Whelpling", item = 268503,
        guide = "Winterspring: search Mazthoril and its approach for Cobalt Whelps, Cobalt Broodlings and Spell Eaters.",
        sources = { [10659] = "Cobalt Whelp", [10660] = "Cobalt Broodling", [10661] = "Spell Eater" },
    },
    {
        name = "Black Tabby Cat", item = 8491,
        guide = "Look for Dalaran Shield Guards, Summoners and Theurgists around Dalaran in Alterac and Hillsbrad, or the rare Dalaran Spellscribe at Ambermill in Silverpine Forest.",
        sources = { [1920] = "Dalaran Spellscribe", [2271] = "Dalaran Shield Guard", [2272] = "Dalaran Theurgist", [2358] = "Dalaran Summoner" },
    },
    {
        name = "Hyacinth Macaw", item = 8494,
        guide = "Stranglethorn Vale: clear Bloodsail camps along the coast near Booty Bay, then check the crews aboard the ships to the south.",
        sources = { [1561] = "Bloodsail Raider", [1562] = "Bloodsail Mage", [1563] = "Bloodsail Swashbuckler",
            [1564] = "Bloodsail Warlock", [1565] = "Bloodsail Sea Dog", [1653] = "Bloodsail Elder Magus",
            [4505] = "Bloodsail Deckhand", [4506] = "Bloodsail Swabby", [2545] = '"Pretty Boy" Duncan' },
    },
    {
        name = "Green Wing Macaw", item = 8492,
        guide = "The Deadmines: look for Defias Pirates on the ship near the end of the dungeon. The Westfall pin marks the entrance.",
        sources = { [657] = "Defias Pirate" },
    },
    {
        name = "Baby Crocolisk", item = 282047,
        guide = "Stormwind City: Sewer Beast is a rare elite that swims through the canals. Follow the water between the marked locations.",
        sources = { [3581] = "Sewer Beast" },
    },
    {
        name = "Minfernal", item = 284214,
        guide = "Felwood: look for the rare infernal Immolatus in Shatter Scar Vale.",
        sources = { [7137] = "Immolatus" },
    },
    {
        name = "Condor Hatchling", item = 282637,
        guide = "Loch Modan: hunt Lord Condar in the southeast for the Shaking Egg.",
        sources = { [14268] = "Lord Condar" },
    },
    {
        name = "Tallstrider Hatchling", item = 284176,
        guide = "Darkshore: look for the rare Strider Clutchmother near the southern coast.",
        sources = { [2172] = "Strider Clutchmother" },
    },
}

-- Preserve the approximate per-kill rates previously shown for whelps.
addon.whelpRates = { [4324] = 0.11, [2725] = 0.09, [1042] = 0.15, [1069] = 0.06,
    [1044] = 0.1, [741] = 0.05, [10659] = 3, [10660] = 0.9, [10661] = 1.4 }
