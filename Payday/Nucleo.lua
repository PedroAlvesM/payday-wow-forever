-- Payday: base comum (dados salvos, eventos, dinheiro, mensagens).
local ADDON, ns = ...
ns.VERSAO = "0.9.33"

-- Eventos: ns.Ouvir("EVENTO", funcao)
local quadro = CreateFrame("Frame")
local ouvintes = {}
function ns.Ouvir(evento, fn)
  if not ouvintes[evento] then
    ouvintes[evento] = {}
    quadro:RegisterEvent(evento)
  end
  table.insert(ouvintes[evento], fn)
end
quadro:SetScript("OnEvent", function(_, evento, ...)
  for _, fn in ipairs(ouvintes[evento]) do fn(...) end
end)

-- Dados salvos. O jogo só grava em disco ao sair ou no /reload.
local PADRAO = { abrirNoLeilao = true, reserva = 40, duracao = 2, aviso = "auto", teto = 50 }

ns.Ouvir("ADDON_LOADED", function(nome)
  if nome ~= ADDON then return end
  _G.PaydayDB = _G.PaydayDB or {}
  _G.PaydayCharDB = _G.PaydayCharDB or {}
  ns.db, ns.char = _G.PaydayDB, _G.PaydayCharDB
  ns.db.mercados = ns.db.mercados or {}
  ns.db.opcoes = ns.db.opcoes or {}
  for k, v in pairs(PADRAO) do
    if ns.db.opcoes[k] == nil then ns.db.opcoes[k] = v end
  end
  ns.db.diario = ns.db.diario or {}
  ns.db.vendedor = ns.db.vendedor or {}
  ns.db.limitado = ns.db.limitado or {} -- preço do que o vendedor tem em quantidade fixa
  ns.db.loja = ns.db.loja or {} -- quanto o vendedor cobra
  ns.db.nomes = ns.db.nomes or {} -- nome de cada item já visto, para procurar fora do jogo
  ns.char.receitas = ns.char.receitas or {}
  ns.char.treinador = ns.char.treinador or {}
  ns.char.compras = ns.char.compras or {}
  ns.char.travados = ns.char.travados or {}
  ns.char.vendas = ns.char.vendas or { itens = {}, vistas = {} }
  ns.Log("carregado " .. ns.VERSAO)
end)

-- Diário curto, para investigar problemas depois do teste.
function ns.Log(texto)
  if not ns.db then return end
  local d = ns.db.diario
  table.insert(d, date("%d/%m %H:%M:%S ") .. texto)
  while #d > 80 do table.remove(d, 1) end
end

function ns.Diga(texto)
  print("|cffe5be5bPayday:|r " .. texto)
end

-- 12345 cobres -> "1o 23p 45c"
-- As moedas desenhadas do próprio jogo; sem elas, a letra colorida.
local function Moeda(n, desenho, letra)
  return desenho and desenho:format(n, 0, 0) or n .. letra
end
function ns.Milhar(n)
  local t = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse()
  return (t:gsub("^%.", ""))
end

function ns.Dinheiro(v)
  if not v then return "?" end
  v = math.floor(v + 0.5)
  local o, p, c = math.floor(v / 10000), math.floor(v / 100) % 100, v % 100
  local t = {}
  if o > 0 then t[#t + 1] = Moeda(o, rawget(_G, "GOLD_AMOUNT_TEXTURE"), "|cffffd700o|r") end
  if p > 0 then t[#t + 1] = Moeda(p, rawget(_G, "SILVER_AMOUNT_TEXTURE"), "|cffc7c7cfp|r") end
  if c > 0 or #t == 0 then t[#t + 1] = Moeda(c, rawget(_G, "COPPER_AMOUNT_TEXTURE"), "|cffeda55fc|r") end
  return table.concat(t, " ")
end

function ns.Idade(quando)
  if not quando then return "nunca" end
  local m = math.floor((time() - quando) / 60)
  if m < 2 then return "agora há pouco" end
  if m < 60 then return "há " .. m .. " min" end
  local h = math.floor(m / 60)
  if h < 48 then return "há " .. h .. " h" end
  return "há " .. math.floor(h / 24) .. " dias"
end

-- Só leitura: escrever no sistema de controle da Blizzard trava o jogo.
function ns.ModoControle()
  return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end

-- Dados fixos de um item. Devolve nil enquanto o jogo ainda não carregou o item.
function ns.InfoItem(item)
  local nome, link, qualidade, _, nivelMin, _, _, pilha, equipLoc, icone, vendedor, classe, sub = C_Item.GetItemInfo(item)
  if not nome then return nil end
  -- O link recebido traz os bônus daquele item; o que o jogo devolve pode vir sem eles.
  if type(item) == "string" and item:find("|H", 1, true) then link = item end
  if type(item) == "number" and ns.db then ns.db.nomes[item] = nome end
  return {
    nome = nome, link = link, qualidade = qualidade, nivelMin = nivelMin or 0, pilha = pilha,
    icone = icone, vendedor = vendedor or 0, classe = classe, sub = sub,
    equipavel = classe == 2 or classe == 4, equipLoc = equipLoc,
  }
end

-- Itens da bolsa, agrupados. Equipamento agrupa pelo link (o bônus muda), o resto pelo ID.
-- Lixo cinza fica de fora: outro addon já vende. Menos o que o jogador comprou no leilão: esse é
-- para revender.
ns.AVISO_CINZA = "Este item é cinza: um addon que vende lixo sozinho pode vendê-lo ao vendedor. Anuncie antes de falar com um."
function ns.LixoIgnorado(id, qualidade) return qualidade == 0 and not ns.Compras.Ultima(id) end
function ns.LerBolsa()
  local grupos, lista = {}, {}
  for bolsa = 0, 5 do
    for espaco = 1, C_Container.GetContainerNumSlots(bolsa) or 0 do
      local c = C_Container.GetContainerItemInfo(bolsa, espaco)
      if c and c.itemID and not ns.LixoIgnorado(c.itemID, c.quality) then
        local info = ns.InfoItem(c.hyperlink or c.itemID)
        if info then
          local chave = info.equipavel and c.hyperlink or c.itemID
          if c.isBound then chave = "v:" .. chave end
          local g = grupos[chave]
          if not g then
            g = { chave = chave, itemID = c.itemID, link = c.hyperlink, info = info,
                  vinculado = c.isBound and true or false, total = 0 }
            grupos[chave] = g
            lista[#lista + 1] = g
          end
          g.total = g.total + (c.stackCount or 1)
          -- Um espaço travado (em uso pelo jogo) não serve para anunciar.
          if not c.isLocked and not g.bolsa then g.bolsa, g.espaco = bolsa, espaco end
        end
      end
    end
  end
  return lista, grupos
end
