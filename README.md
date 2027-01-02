# Payday

An addon for World of Warcraft Forever (interface 16001) that tells you what your loot is worth. It shows the auction house and vendor price of each item in your bags, gives a verdict, and helps you list items, all from a controller.

> **Status (January 1, 2027): version 0.9.33.** Browsing and selling at the auction house with a controller has been tried in the game. The tabs, crafting profit, material estimates, gear comparison, finds, buying opportunities, the buying guide, cancelling and sales tracking still need testing there. The logic passes automated tests against a simulated game client. Expect rough edges.

**The addon's interface and commands are in Brazilian Portuguese.** This page explains them in English.

## Features

- **Auction house scan** started by you, with prices saved between sessions.
- **Item tooltip** with the auction price, the vendor price, how many you have in your bags and bank, and a verdict. It also shows how many units disappeared from the auction house in the last 24 hours, or "dados insuficientes" (not enough data) until there are enough scans.
- **Selling panel** that lists only the items worth posting, with a suggested price. You confirm every sale.
- **Loot alert** when something valuable drops.
- **Gear comparison** between items in your bags and what you are wearing, based on your class and talents.
- **Finds:** gear on the auction house that beats yours and fits your budget.
- **Buying opportunities:** items priced low enough to resell or use in your profession. You can buy or bid, and you confirm every purchase.
- **Buying guide:** with optional data from TradeSkillMaster, opportunities are limited to items that really sell, and a watch list shows what is worth buying when the price drops.
- **Listed items:** your auctions compared with today's market, with advice on whether to keep or cancel each one.
- **Best sellers:** an estimate of what sells most on the auction house, plus your own real sales.
- **Controller support** for every action in the panel, with no typing. With a controller, the card shows the game's description of the selected item.

## Verdicts

| In game | Meaning | When it appears |
|---|---|---|
| **EQUIPAR** | Equip it | It scores better than what you are wearing, and you can use it now |
| **ANUNCIAR** | List it | After the 5% auction cut, it pays at least 20% more than a vendor, and the total gain is above 10 copper per character level |
| **GUARDAR** | Keep it | You need it to level a profession (see below), or it is a tool, a recipe or a quest item |
| **ESPERAR** | Wait | You bought it, and selling now would lose money. It shows the lowest listing price that gets back what you paid, after the auction cut. You can still list it |
| **PODE VENDER** | Safe to vendor | The auction house isn't worth it, or the item is bound to you |

You may also see **FALTA ESCANEAR** (no prices yet, run a scan) and **NÃO TEM VENDA** (vendors don't buy it and it has no worthwhile auction price).

Gray items are ignored, except the ones you bought at the auction house: those show up in **Vender** so you can resell them. If another addon sells your junk automatically, list them before you talk to a vendor. Your professions and level are read from the game. Recipes are read when you open a profession window, so open it again after you gain skill points.

### How much material to keep

The addon estimates how much of each material you need to gain up to 25 more skill points, stopping at your current skill cap. It uses the recipes you know, their colors and the quantities each one needs. Orange recipes count as a sure point, yellow as 75% and green as 25%. These rates are assumptions, so treat the result as an average. If you can craft an intermediate item, such as a bolt of cloth, its materials count too.

For each material, it picks the recipe that uses the least of it per point and tells you which one. Two professions that share a material add up. Open each profession window once so it can read your recipes. Until then it sets aside 40. When you open the window, it also prints the cheapest recipe to level with and its shopping list. Recipes you haven't learned yet are not included.

If only recipes you haven't learned use a material, the addon tells you at what skill level the first one opens and how far you are. Within 15 points it suggests keeping the material. Further away, it suggests selling now and buying it back later if the price is good. The profession window doesn't show that level, but the trainer does, so talk to your profession trainer once. Recipes the trainer doesn't teach have no known level.

To keep a fixed amount instead, use `/payday reserva 20`. `/payday reserva auto` goes back to the estimate.

## Controller

The panel opens on its own at the auction house. It has eight tabs:

| Tab | What it shows |
|---|---|
| **Início** | The first screen: what you spent, what you earned and your profit at the auction house |
| **Vender** | Everything in your bags that can be listed, with the ones worth it first and the ones to keep last. Away from the auction house it is called **Bolsa** and also includes what only a vendor buys. Items nobody buys and profession tools are left out. What was in your bank the last time you opened it comes at the end with its own verdict, marked "no banco" (in the bank): it can't be listed until you take it out |
| **Oportunidades de compra** | Items that are cheap right now, only at the auction house |
| **Vale ficar de olho** | Items that sell well in your region and fit your gold, with the highest price worth paying. Needs the [guide data](#buying-guide) |
| **Anunciados** | Your current auctions |
| **Profissões** | What you can craft with your professions and how much each item earns |
| **Para seu personagem** | Affordable gear that is better than yours, only at the auction house |
| **Estatísticas** | What leaves the market the most and your own sales |

The list grows with the number of items, up to what fits on your screen (**Profissões** stays small), and a scroll bar shows where you are when there are more. The selected item's details stay at the bottom. With a mouse, you can also use the wheel or drag the bar, and hovering an item opens the game's tooltip for it.

The bottom of the panel shows only the buttons that work right now. These apply while it is open:

| Button | Action |
|---|---|
| D-pad up / down | Choose an item |
| D-pad left / right | Lower or raise the price by 5% |
| A | Prepare the sale; press A again to confirm |
| B | Cancel the prepared sale, or close the panel |
| X | Scan the auction house |
| Y | Duration: 2, 8 or 24 hours |
| LB / RB | Quantity |
| LT / RT (triggers) | Previous or next tab. Pressing the right stick (R3) also goes to the next tab |
| L3 (press the left stick) | Close or reopen the panel at the auction house |

## Gear comparison and finds

The addon reads your class and the talent tree with the most points, then scores each item with its own approximate stat weights. For melee classes, the value of Strength and Agility comes from the game's own numbers for your character. The weights are meant for leveling and are not a simulation. For Enhancement shamans, Intellect also counts the points spent in Mental Dexterity and Mental Quickness. The card says which talent tree was used, and tells you when it found no talent points and had to guess. A difference under 5% is ignored. Trinkets, relics, "Equip:" effects, set bonuses and weapon speed are not scored, so read the item before you swap. The addon never equips or buys anything.

At the auction house, open the **Para seu personagem** tab or run `/payday achados`. The addon asks for gear you can use near your level, then checks up to 25 candidates live, because bonuses vary between auctions. It ranks them by gain for the price and shows up to 12. By default, a find costs at most 50% of your gold. Press A to mark one as an auction house favorite, then buy it from the game's own favorites list. That list can show other versions of the item, so check the price and stats first.

## Buying opportunities

Open the **Oportunidades de compra** tab at the auction house or run `/payday oportunidades`. After each full scan, the addon looks for items listed below their vendor price or well below the price seen in earlier scans, then checks up to 40 of them live (60 with the [buying guide](#buying-guide) data). This includes cheap materials such as cloth, but never gray items. The tab opens right away with your last list, says how old it is, and corrects each item as it is checked again. An old price can't be bought before it is checked.

When it makes sense to stop at more than one price, the item shows up once for each of them, cheapest first, with its own total, resale price and profit. The game always sells the cheapest units first, so a line marked "até" (up to) also includes the cheaper ones, and the card says how many at each price. Items sold one by one show how many there are at that price ("1 de 10"). Prices that leave no room for profit aren't listed. A line that costs more than your gold still shows up, with the total in red and how many you can buy today, as long as you can afford at least one unit. The addon only suggests how much to spend; you choose. The suggested selling price looks at quantities: when only a few units are cheaper (up to 5% of everything listed), it skips them and goes just below the first large quantity (at least 10 times those few). Resale estimates use the same rule. At the auction house, the selling list shows the lowest, median, highest and suggested price of every item in your bags. The median counts units, not auctions. A "+" on the median or the highest means the game has not sent all the auctions, so the real one may be higher. An item stays on the buying list only if selling right away, at the price the remaining auctions allow, still makes a profit after the 5% cut with the gold you have. The addon doesn't count on cheaper auctions running out. The card also shows the lowest price that avoids a loss and, for stackable goods, the deposit, which the game returns when the item sells. Once the game confirms a purchase, the units you bought leave the list right away, and the addon checks that item again. Items that a game vendor (NPC) of your faction also sells are hidden, because buyers may get them there. The checkbox **Mostrar itens vendidos por NPCs** (off by default; Y on the controller) shows them, with a small NPC tag on the icon. The list of vendors comes from [Questie](https://github.com/Questie/Questie), if installed; it has no prices or stock. Without Questie, the addon only knows the shops you have opened.

Listings far above the others (more than 3x the cheapest one) don't count as a base, and a resale price above 20x what you pay is never shown.

The list shows the price per unit, the total you pay, the average price per unit, the resale price per unit, the total you get if everything sells (after the auction house cut) the estimated profit and the estimated outflow per day (**Saída estimada**).

The card puts the price of the opportunity next to the item's typical price and to the estimated outflow per day, which counts units that disappeared between scans: sold, expired or cancelled. The typical price is the middle one among your scans: asking prices, not real sales. It needs at least 3 scans taken 3 hours or more apart, and until then the card shows today's average of the other listings, without the outliers. Gear has no typical price, because bonuses vary.

Each opportunity also shows the possible profit and what the estimate is based on:

Profit marked with "~" is an estimate that depends on reselling. Only "CERTO" is certain, because the vendor pays more.

- **Green:** the vendor pays more than the price, so you don't need to resell it.
- **Yellow-green:** at least 3 earlier scans and 3 other listings support the resale price.
- **Blue:** a material your profession uses, at least 20% below its usual price. It is for using, not reselling.
- **Orange:** weak evidence. Read the details before you buy.

Each opportunity suggests how much to spend: up to 50% of your current gold for green, 25% for yellow-green and blue, and 10% for orange. The quantity starts at that suggestion, but you decide: LB and RB change it. The addon tells you when you are above the suggestion and never blocks you. Keep some gold, because posting items costs a deposit. If you buy only part of a cheap stack, the addon tells you how many are left at that price. The list goes by color, then by profit for the money spent.

Resale profit already subtracts the 5% cut, but not the deposit, and nothing guarantees a sale. Scans less than 3 hours apart count as one, so estimates improve over a few days.

There are two ways to get an item:

- **Buyout:** works for everything. LB and RB change the quantity of stackable goods.
- **Bid:** the game only allows it on single items such as gear and recipes. Your gold leaves right away and comes back by mail if someone outbids you. A scan doesn't show bids, so the addon only looks for them on the items it checks live.

The first press of A checks the price again without spending anything. The second press buys or bids. If the price went up, the purchase is cancelled.

## Buying guide

The game only shows asking prices, not sales. To know what people really buy, the addon can read the public [TradeSkillMaster](https://tradeskillmaster.com) data for WoW Forever. Addons can't access the internet, so a small program on your computer downloads it:

- **Mac:** double-click `Atualizar guia.command`.
- **Linux, or any system with Python 3:** `python3 atualizar_guia.py "/path/to/_forever_"`. See [Linux](#linux). Add `--regiao eu` for Europe; the default is the US.

It creates a separate addon folder, `Payday_Dados`, next to `Payday`. Restart the game the first time. After later updates, `/reload` is enough. The data changes once a day, and the program skips the download when nothing is new.

With the data:

- **Oportunidades de compra** only suggests reselling items that sell often: at least 5 sales per day and 30% of auctions sold, in the region. The resale price is never above the region's average sale price or market value, whichever is lower. The suggested quantity never exceeds one day of estimated sales; you can still choose more. Items a vendor buys for more, and materials for your profession, still appear as before.
- **Vale ficar de olho** (worth watching), or `/payday guia`, works anywhere. It lists up to 20 items with at least 20 sales per day in the region, with the highest price that still leaves 25% after the auction cut. Each one fits in a quarter of your gold. Items already below that price come first, and gear ranks below materials. To buy, use the opportunities tab.

Limits: these are averages for the whole region, not for your realm, and nothing guarantees a sale. For gear with random bonuses, the average mixes all versions, so those stay marked as weak evidence. Without the data, both tabs say so, and opportunities fall back to your own scans. After 3 days, the addon warns that the data is old.

Pricing data from [TradeSkillMaster](https://tradeskillmaster.com). This project is not affiliated with or endorsed by TradeSkillMaster. Their [terms](https://tradeskillmaster.com/public-data) don't allow republishing the data in bulk, so it is not in this repository. Don't share your `Payday_Dados` folder.

## Listed items

Open the **Anunciados** tab or run `/payday anunciados`. At the auction house, the addon reads your auctions and compares each one with the other listings right away. For each auction, a card shows your price, the lowest price from others, the typical price (half of what others have listed costs that or less), how many units are cheaper than yours, the time left and a rating:

| In game | Meaning |
|---|---|
| **VALE RETIRAR** | Others are cheaper, and relisting at the suggested price still beats a vendor |
| **BARATO DEMAIS** | You could ask for much more, but it should sell soon as it is |
| **CARO: ESPERE** | Others are cheaper, but cancelling isn't worth it |
| **QUASE NO PREÇO**, **NO PREÇO**, **SÓ VOCÊ** | Keep it: close to the lowest price, at the lowest price, or the only one |
| **COM LANCE**, **VENDIDO** | Someone has bid, or it has sold |
| **SÓ LANCE**, **FALTA CONFERIR**, **JÁ VENCEU** | Bid only, not compared yet, or past its time |

Leaving an auction up costs nothing, but cancelling loses the deposit. The game never shows the deposit later, so the addon only knows it for items you listed from its own panel. Gear is compared only with the same bonus.

To cancel, press A, read what you lose, and press A again. The addon never cancels by itself. Your list is saved, so you can read it anywhere, with the time it was last checked.

## What you paid

The addon remembers what you paid for each item and uses the average of the units you haven't sold yet, taking the oldest ones out first when a sale invoice shows up in your mailbox. Units you later use, vendor or destroy still count in that average. It records purchases right away in the **Oportunidades de compra** tab, and from the purchase invoices in your mailbox for anything else, including bids you won. Open the mailbox before collecting those. The cards in **Vender** and **Anunciados** then show what you paid and your profit or loss per unit after the auction cut, and you get a warning before listing at a loss. Purchases made before version 0.9.31 only include the last one of each item. Items you looted or crafted have no purchase price and are compared with the vendor only.

The **Início** tab adds everything up. Purchases made in Payday count right away, others when you open the mailbox, and each one counts once. Sales count when you open the mailbox, after the auction cut. Items you bought and haven't sold yet count as spent, and lost deposits aren't included. Purchases made before version 0.9.30 only include the last one of each item.

The cards also say how many times you have listed an item, counting from version 0.9.30. Auctions of the same item created within 10 minutes of each other count as one time.

## Best sellers

Open the **Estatísticas** tab or run `/payday vendidos`, anywhere. RB changes the order between gold and quantity, and Y switches between two views:

- **Market (estimate):** the game doesn't share other players' sales. The addon counts what disappeared between full scans, but expired and cancelled auctions disappear too, and new listings hide sales. It needs at least 3 full scans covering 3 hours or more. Gaps over 24 hours are ignored.
- **Time left:** when the game reports it for every listing of an item, the live checks in **Oportunidades de compra** also split what disappeared into units with time to spare (probable sales, though cancelled auctions look the same) and units that may have expired. `/payday tempo` tells you whether the game reported it.
- **Your sales (real):** read from the sale invoices in your mailbox. Open the mailbox before collecting the gold, or the sale isn't counted.

## What to craft

Open the **Profissões** tab or run `/payday fazer`, anywhere. It lists every item you can craft, from all your professions, with the most profitable first. Open each profession window once so it can read your recipes.

Profit is what you receive after the auction cut minus the cost of the materials. Each material counts at its cheapest source: a vendor, the auction house or crafting it yourself. Vendor prices for things like thread and salt are only known after you open that vendor's shop once. Materials you already have still count at their price, because you could sell them.

| Label | Meaning |
|---|---|
| **COMPENSA** | You profit even if you buy all the materials |
| **SE JÁ TIVER** | Buying the materials loses money, but crafting beats selling the ones you have |
| **PREÇO INCERTO** | Very few are listed, so the price may not be real |
| **NÃO COMPENSA** | The materials are worth the same or more on their own |
| **FALTA PREÇO** | A material has no known price |

The card also shows how many you can make with what is in your bags and whether the recipe still gives skill points. It uses the lowest price from the last scan, so buying many materials can cost more, and the auction deposit isn't included. The addon only shows the numbers. You craft in the profession window.

## Loot alert

When you loot something that earns much more at auction than at a vendor, an on-screen alert appears for 6 seconds with a sound. The default minimum gain is 50 copper per character level. Rare items with no scanned price also trigger it. So does an item that is better than what you are wearing. Price alerts need a scan first.

## Commands

All of them work in macros. The main actions can also be bound to keys in the game's options.

| Command | Action |
|---|---|
| `/payday` | Open or close the panel, anywhere |
| `/payday escanear` | Scan the auction house |
| `/payday item` | Print the verdict for the last selected item |
| `/payday anunciar` | Prepare the sale; run it again to confirm |
| `/payday proximo`, `anterior` | Next or previous item |
| `/payday maispreco`, `menospreco` | Raise or lower the price |
| `/payday maisqtd`, `menosqtd` | Raise or lower the quantity |
| `/payday duracao` | Change the duration |
| `/payday profissoes` | Show your professions and what you need to level them |
| `/payday reserva 20`, `reserva auto` | Keep a fixed amount of each profession material, or estimate it from your recipes |
| `/payday aviso 10` | Alert only for gains of 10 silver or more |
| `/payday aviso auto`, `aviso desligar` | Default alert minimum, or alerts off |
| `/payday travar` | Lock or unlock the last item alerted or selected |
| `/payday achados` | Switch between selling and finds, at the auction house |
| `/payday oportunidades` | Switch between selling and buying opportunities, at the auction house |
| `/payday guia` | Show or leave the watch list |
| `/payday anunciados` | Show or leave your listed items |
| `/payday vendidos` | Show or leave the market statistics |
| `/payday vender` | Show or leave the selling list |
| `/payday tempo` | Tell whether the last live check got the time left of the listings |
| `/payday fazer` | Show or leave what is worth crafting |
| `/payday teto 30` | Finds cost at most 30% of your gold |
| `/payday comparar` | Show the score of the last selected item and of what you are wearing, stat by stat |
| `/payday arvore 2`, `arvore auto` | Set the talent tree by hand, or read it from the game |
| `/payday auto` | Toggle opening the panel at the auction house |
| `/payday status` | Version and diagnostic information |
| `/payday ajuda` | Help |

`travar` uses the game's own item lock. **What that lock prevents has not been confirmed in the game, so don't rely on it to protect an item.**

## Install

1. Download this repository (**Code > Download ZIP**) and unzip it.
2. Copy the `Payday` folder, not the whole repository, into `World of Warcraft/_forever_/Interface/AddOns/`.
3. Check that `AddOns/Payday/Payday.toc` exists, then start the game. If it was already running, restart it.

On a Mac with the default game location, `./instalar.sh` does the copy for you.

Prices are saved in `_forever_/WTF/Account/<account>/SavedVariables/Payday.lua`. The game writes that file only when you log out or run `/reload`.

### Linux

This covers handhelds such as the ROG Ally on Bazzite. The game runs inside a Wine or Proton folder, and the location depends on the launcher. To find it:

```bash
find ~ /run/media /var/mnt -type d -name _forever_ 2>/dev/null
```

Save the result, quotes included, so the next commands can use it:

```bash
export PAYDAY_WOW="/path/to/World of Warcraft/_forever_"
```

Download the repository, then install the addon and the buying guide data with the game closed:

```bash
git clone https://github.com/PedroAlvesM/payday-wow-forever.git ~/payday-wow-forever
cd ~/payday-wow-forever
./instalar.sh "$PAYDAY_WOW/Interface/AddOns"
python3 atualizar_guia.py "$PAYDAY_WOW"
```

To update later, run `git pull` in that folder and repeat the last two commands.

## Ask Claude about your data (MCP)

`mcp/payday_mcp.py` is an optional local [MCP](https://modelcontextprotocol.io) server. It lets Claude Code, running on the same computer as the game, answer questions such as "what should I sell today?" or "where did I lose money?". It needs Python 3 and nothing else. It only reads the addon's saved file and the buying guide data, never writes to them and never goes online. What Claude reads becomes part of your conversation with it. Answers are in Portuguese.

On a Mac with the default game location:

```bash
claude mcp add payday --scope user -- python3 "$PWD/mcp/payday_mcp.py"
```

On Linux, or with the game elsewhere, run this in the repository folder, with `PAYDAY_WOW` set as above:

```bash
claude mcp add payday --scope user -- python3 "$PWD/mcp/payday_mcp.py" "$PAYDAY_WOW"
```

Then open a new Claude Code session. The game writes the saved file only on `/reload` or when you log out, so answers show the date of the data. To remove it: `claude mcp remove payday -s user`.

## Tests

```bash
python3 testes/rodar.py
python3 testes/atualizar.py
python3 mcp/testar.py
```

The first and the last need Docker. The addon tests run on the Lua interpreter inside the `redis:7-alpine` image, with no network access.
