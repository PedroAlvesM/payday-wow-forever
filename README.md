# Payday

An addon for World of Warcraft Forever (interface 16001) that tells you what your loot is worth. It shows the auction house and vendor price of each item in your bags, gives a verdict, and helps you list items, all from a controller.

> **Status (December 27, 2026): version 0.2.0, not yet tested in the game.** The logic passes automated tests against a simulated game client. Expect rough edges.

**The addon's interface and commands are in Brazilian Portuguese.** This page explains them in English.

## Features

- **Auction house scan** started by you, with prices saved between sessions.
- **Item tooltip** with the auction price, the vendor price and a verdict.
- **Selling panel** that lists only the items worth posting, with a suggested price. You confirm every sale.
- **Loot alert** when something valuable drops.
- **Controller support** for every action in the panel, with no typing.

## Verdicts

| In game | Meaning | When it appears |
|---|---|---|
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
| L3 (press the left stick) | Close or reopen the panel at the auction house |

## Loot alert

When you loot something that earns much more at auction than at a vendor, an on-screen alert appears for 6 seconds with a sound. The default minimum gain is 50 copper per character level. Rare items with no scanned price also trigger it. Other alerts need a scan first.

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
