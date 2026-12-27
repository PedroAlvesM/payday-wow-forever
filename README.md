# Payday

Addon para World of Warcraft Forever (interface 16001). Mostra na bolsa quanto o item vale no leilão e no vendedor, dá um veredito e ajuda a anunciar, tudo pelo controle.

**Estado (27/12/2026):** versão 0.2.0. A lógica passa nos testes com um jogo simulado. **Ainda não foi testado dentro do jogo.**

## Veredito

| Veredito | Quando aparece |
|---|---|
| **Anunciar** | No leilão, já sem os 5% de taxa, paga pelo menos 20% a mais que o vendedor, e o ganho total passa de 10 cobres por nível seu |
| **Guardar** | Uma receita das suas profissões usa o item (até 40 de cada), ou é ferramenta, receita ou item de missão |
| **Pode vender** | O leilão não compensa, ou o item está vinculado a você |

O lixo cinza é ignorado. As profissões e o nível vêm do jogo. As receitas são lidas quando você abre a janela da profissão; abra de novo quando subir de nível nela.

## Aviso no saque

Quando você saqueia algo que rende bem mais no leilão que no vendedor, aparece um aviso na tela por 6 segundos, com som. O mínimo é 50 cobres por nível (no nível 16, 8 pratas). Item raro sem preço no scan também avisa. Precisa de um scan feito antes.

`/payday aviso 10` muda o mínimo para 10 pratas; `aviso auto` volta ao automático; `aviso desligar` desliga.

`/payday travar` trava ou destrava o último item avisado ou selecionado, usando a trava do próprio jogo. No leilão ela sai sozinha. **Ainda falta confirmar no jogo o que essa trava impede.**

## Controle (com o painel aberto)

| Botão | Ação |
|---|---|
| Direcional cima/baixo | Escolher o item |
| Direcional esquerda/direita | Preço 5% menor ou maior |
| A | Preparar a venda; A de novo confirma |
| B | Cancelar a venda preparada, ou fechar |
| X | Escanear o leilão |
| Y | Duração: 2, 8 ou 24 horas |
| LB / RB | Quantidade |
| L3 (apertar o analógico esquerdo) | Fechar e reabrir o painel no leilão |

## Comandos (servem em macros)

`/payday` abre o painel em qualquer lugar. Também: `escanear`, `item`, `anunciar`, `proximo`, `anterior`, `maispreco`, `menospreco`, `maisqtd`, `menosqtd`, `duracao`, `profissoes`, `status`, `auto` (liga/desliga abrir sozinho no leilão), `reserva 40`.

## Instalar

Copie a pasta `Payday` para `World of Warcraft/_forever_/Interface/AddOns/`. No Mac, `./instalar.sh` faz isso. Com o jogo aberto, use `/reload` depois de atualizar.

Os preços ficam em `_forever_/WTF/Account/<conta>/SavedVariables/Payday.lua`. O jogo só grava ao sair ou no `/reload`.

## Testes

`python3 testes/rodar.py` (precisa do Docker e da imagem `redis:7-alpine`, usada só pelo Lua 5.1 que vem nela).
