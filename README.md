# Muufo Moolah

(Called Muufo AH before; its folder in AddOns, its saved settings and its commands are the same.)

A small WoW: Forever addon for the PvP Horde auction house. Under every item's tooltip it shows:

- **AH**: the lowest price on the auction house (hold **Shift** to see how old it is, and the price of the whole stack)
- **below / above average**: when the market price now is 10% or more away from the average price of the last 14 days (the market price: the cheapest 15-30% of the units on sale each hour, the way TradeSkillMaster counts it) (hold **Shift** for the usual price, the lowest, the highest and, after two weeks, the best time to sell and to buy)
- **Disenchant**: what the item is worth when disenchanted (hold **Shift** to see the dust, essence and shard)
- **Vendor**: what a merchant pays for it
- **BEST**: beside the one of the three that pays most
- for things you can craft: the **profit** after the 5% auction cut (hold **Shift** for the full sum)
- for materials: what the crafts made from them sell for

In the game: **/muuench** opens the Enchants tab (every enchant by the piece it goes on, its materials and their price; with the
auction house open it buys the missing ones, two clicks a material), **/muuah** opens the Prices tab (any item by any part of its name), **/muucraft** the Best crafts tab,
**/muuj** the Journal (what drops from which boss in the dungeons and raids that are in WoW Forever now, and the
recipes that drop there), **/muubags** the bags' size (one window for every bag; B opens it; /muubags 110 sets the size), **/muugh** the Run card (the time since you entered the dungeon, the dungeons
entered in the last hour of the 5 the game allows and when the next is free, and a farming session you start, pause,
end and reset from its right-click menu: money looted, items at their vendor price, the total and per hour; the menu
also resets the dungeon and locks the card), **/muuopt** the options. Every search also takes a kind of item: *helmet*, *arrows*,
*bullets*, *ring*, *plate*.

When a profession cooldown is over (a transmute, Mooncloth), on any of your characters, a READY TO CRAFT card
shows near the top of the screen with the raid warning sound, and a line in chat (/muuopt can turn it off;
/muucd shows how it looks). When the loaded auction prices are more than 70 minutes old, newer ones are surely on disk:
a small NEW AH PRICES card says so (at most once an hour, after a fight, outside dungeons and raids); a click
reloads.

## Licence

Muufo Moolah is free software under the GNU General Public License, version 2 (LICENSE). The Journal's loot tables
come from [AtlasLoot Forever](https://www.curseforge.com/projects/1422985) by sliccer (GPL-2.0), made into
`JournalData.lua` by `tools/journal_db.py`; the Enchants tab's materials come from it too (`tools/enchant_db.py`).

## Install (one command)

1. Press the **Windows** key, type **PowerShell** and open it.
2. Paste this line and press **Enter**:

   ```
   irm https://raw.githubusercontent.com/avtobavachka/Muufo-AH/main/install.ps1 | iex
   ```

3. When it says **Done**, start the game (or exit it fully and start it again) and tick **Muufo Moolah** under
   AddOns on the character screen.

Run the same line again to update the addon.

## Install by hand (step by step)

1. **Download** [MuufoAH.zip](https://github.com/avtobavachka/muufo-ah/releases/download/latest/MuufoAH.zip).
2. **Open your WoW addons folder.** It is usually
   `C:\Games\World of Warcraft\_forever_\Interface\AddOns` or
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`.
3. **Unzip** MuufoAH.zip into that folder. You must end up with a folder named `MuufoAH` directly inside
   `AddOns`, and inside it a file named `MuufoAH.toc`. Not `AddOns\MuufoAH\MuufoAH\...`.
4. **Open the `MuufoAH` folder and double-click `StartMe.bat`.** A black window opens, downloads the prices
   and says **Done**. Press any key to close it.
   - If Windows says *"Windows protected your PC"*: click **More info**, then **Run anyway**.
   - If it says it *could not create the update task*: right-click `StartMe.bat`, choose
     **Run as administrator**.
5. **Start the game** (or, if it is already running, exit it fully and start it again: a new addon is only
   found at start). On the character screen click **AddOns** and make sure **Muufo Moolah** is ticked.
6. **In the game, open each profession window once** on every character that has a crafting profession.
   That is how Muufo Moolah learns your recipes.

From now on the prices download by themselves every 2 minutes while the PC is on. The game reads them
when you log in or type **/reload**.

## Turn off the other price lines

If another addon also prints auction prices in the tooltip, turn that off so the lines do not repeat:

- **Cheap Upgrades**: its "Lowest AH price" line
- **FojjiCore**: in its tooltip options, untick "Show the auction price"

## Uninstall

Double-click `Uninstall.bat` in the `MuufoAH` folder (it stops the downloads), then delete the folder.

## How it works

A GitHub job (`.github/workflows/prices.yml`) fetches the PvP Horde auction house of WoW: Forever from
Blizzard's API every 15 minutes and publishes it as `Data.lua` on the branch `data`. `StartMe.bat` creates a
Windows task that downloads that file into the addon folder. Nothing on your PC talks to Blizzard, and no
key is needed on your PC.
