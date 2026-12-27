# Payday

An addon for World of Warcraft Forever (interface 16001) that tells you what your loot is worth. It shows the auction house and vendor price of each item in your bags, gives a verdict, and helps you list items, all from a controller.

> **Status (December 27, 2026): version 0.5.1.** The panel has been seen opening in the game with a controller; everything else, including the gear comparison, finds, buying opportunities and sales tracking, is not yet tested there. The logic passes automated tests against a simulated game client. Expect rough edges.

**The addon's interface and commands are in Brazilian Portuguese.** This page explains them in English.

## Features

- **Auction house scan** started by you, with prices saved between sessions.
- **Item tooltip** with the auction price, the vendor price and a verdict.
- **Selling panel** that lists only the items worth posting, with a suggested price. You confirm every sale.
- **Loot alert** when something valuable drops.
- **Gear comparison** between items in your bags and what you are wearing, based on your class and talents.
- **Finds:** gear on the auction house that beats yours and fits your budget.
- **Buying opportunities:** items priced low enough to resell or use in your profession, within the gold you have now. You can buy or bid, and you confirm every purchase.
- **Best sellers:** an estimate of what sells most on the auction house, plus your own real sales.
- **Controller support** for every action in the panel, with no typing.

## Verdicts

| In game | Meaning | When it appears |
|---|---|---|
| **EQUIPAR** | Equip it | It scores better than what you are wearing, and you can use it now |
| **ANUNCIAR** | List it | After the 5% auction cut, it pays at least 20% more than a vendor, and the total gain is above 10 copper per character level |
| **GUARDAR** | Keep it | One of your profession recipes uses it (up to 40 of each), or it is a tool, a recipe or a quest item |
| **PODE VENDER** | Safe to vendor | The auction house isn't worth it, or the item is bound to you |

You may also see **FALTA ESCANEAR** (no prices yet, run a scan) and **NÃO TEM VENDA** (vendors don't buy it and it has no worthwhile auction price).

Gray items are ignored. Your professions and level are read from the game. Recipes are read when you open a profession window, so open it again after you gain skill points.

## Controller

These apply while the panel is open. It opens on its own at the auction house.

| Button | Action |
|---|---|
| D-pad up / down | Choose an item |
| D-pad left / right | Lower or raise the price by 5% |
| A | Prepare the sale; press A again to confirm |
| B | Cancel the prepared sale, or close the panel |
| X | Scan the auction house |
| Y | Duration: 2, 8 or 24 hours |
| LB / RB | Quantity |
| R3 (press the right stick) | Switch between selling and finds |
| RT (right trigger) | Switch between selling and buying opportunities |
| LT (left trigger) | Switch between selling and best sellers |
| L3 (press the left stick) | Close or reopen the panel at the auction house |

## Gear comparison and finds

The addon reads your class and the talent tree with the most points, then scores each item with its own approximate stat weights. They are meant for leveling and are not a simulation. A difference under 5% is ignored. Trinkets, relics, "Equip:" effects, set bonuses and weapon speed are not scored, so read the item before you swap. The addon never equips or buys anything.

At the auction house, press R3 or run `/payday achados`. The addon asks for gear you can use near your level, then checks up to 25 candidates live, because bonuses vary between auctions. It ranks them by gain for the price and shows up to 12. By default, a find costs at most 50% of your gold. Press A to mark one as an auction house favorite, then buy it from the game's own favorites list. That list can show other versions of the item, so check the price and stats first.

## Buying opportunities

Press RT at the auction house or run `/payday oportunidades`. After each full scan, the addon looks for items listed below their vendor price or well below the price seen in earlier scans, then checks up to 40 of them live. This includes cheap materials such as cloth. Each opportunity shows its cost, the possible profit and what the estimate is based on:

- **Green:** the vendor pays more than the price, so you don't need to resell it.
- **Yellow-green:** at least 3 earlier scans and 3 other listings support the resale price.
- **Blue:** a material your profession uses, at least 20% below its usual price. It is for using, not reselling.
- **Orange:** weak evidence. Read the details before you buy.

Each opportunity suggests how much to spend: up to 50% of your current gold for green, 25% for yellow-green and blue, and 10% for orange. The quantity starts at that suggestion, but you decide: LB and RB go up to all the gold you have. The addon tells you when you are above the suggestion and never blocks you. Keep some gold, because posting items costs a deposit. When a cheap stack doesn't fit, the addon can suggest part of it and tells you how many are left at that price. The list goes by color, then by profit for the money spent.

Resale profit already subtracts the 5% cut, but not the deposit, and nothing guarantees a sale. Scans less than 3 hours apart count as one, so estimates improve over a few days.

There are two ways to get an item:

- **Buyout:** works for everything. LB and RB change the quantity of stackable goods.
- **Bid:** the game only allows it on single items such as gear and recipes. Your gold leaves right away and comes back by mail if someone outbids you. A scan doesn't show bids, so the addon only looks for them on the items it checks live.

The first press of A checks the price again without spending anything. The second press buys or bids. If the price went up, the purchase is cancelled.

## Best sellers

Press LT in the panel or run `/payday vendidos`, anywhere. RB changes the order between gold and quantity, and Y switches between two views:

- **Market (estimate):** the game doesn't share other players' sales. The addon counts what disappeared between full scans, but expired and cancelled auctions disappear too, and new listings hide sales. It needs at least 3 full scans covering 3 hours or more. Gaps over 24 hours are ignored.
- **Your sales (real):** read from the sale invoices in your mailbox. Open the mailbox before collecting the gold, or the sale isn't counted.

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
| `/payday profissoes` | Show your professions and which recipes were read |
| `/payday reserva 40` | How many of each profession material to keep |
| `/payday aviso 10` | Alert only for gains of 10 silver or more |
| `/payday aviso auto`, `aviso desligar` | Default alert minimum, or alerts off |
| `/payday travar` | Lock or unlock the last item alerted or selected |
| `/payday achados` | Switch between selling and finds, at the auction house |
| `/payday oportunidades` | Switch between selling and buying opportunities, at the auction house |
| `/payday vendidos` | Show or leave the best sellers |
| `/payday teto 30` | Finds cost at most 30% of your gold |
| `/payday comparar` | Show the stats read from the last selected item and compare it |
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

## Tests

```bash
python3 testes/rodar.py
```

This needs Docker. The tests run on the Lua interpreter inside the `redis:7-alpine` image, with no network access.
