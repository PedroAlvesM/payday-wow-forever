-- Aviso na hora do saque e trava de item.
local _, ns = ...
local S = {}
ns.Saque = S

---------------------------------------------------------------- quando avisar
-- Ganho mínimo sobre o vendedor, em cobres. Automático: 50 cobres por nível (nível 16 = 8 pratas).
function S.Minimo(nivel)
  local a = ns.db.opcoes.aviso
  return type(a) == "number" and a or nivel * 50
end

-- d = { vinculado, qualidade, leilao, vendedor, qtd, minimo }. Devolve "valioso", "raro" ou nil.
function S.Classificar(d)
  if d.vinculado or d.qualidade == 0 then return nil end
  if not d.leilao then return d.qualidade >= 3 and "raro" or nil end
  local ganho = math.floor(d.leilao * (1 - ns.Mercado.TAXA)) - d.vendedor
  return ganho > 0 and ganho * d.qtd >= d.minimo and "valioso" or nil
end

---------------------------------------------------------------- aviso na tela
-- Só texto, sem capturar botão nenhum: pode aparecer no meio da luta.
local f = CreateFrame("Frame", "PaydayAviso", UIParent, "BackdropTemplate")
f:SetSize(460, 64)
f:SetPoint("TOP", 0, -170)
f:SetFrameStrata("HIGH")
f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
f:SetBackdropColor(0.06, 0.05, 0.04, 0.9)
f:SetBackdropBorderColor(0.9, 0.75, 0.36, 1)
f:EnableMouse(false)
f:Hide()
local icone = f:CreateTexture(nil, "ARTWORK")
icone:SetSize(44, 44)
icone:SetPoint("LEFT", 10, 0)
local texto = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
texto:SetPoint("LEFT", 64, 10)
texto:SetWidth(385)
texto:SetJustifyH("LEFT")
texto:SetWordWrap(false)
local detalhe = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
detalhe:SetPoint("LEFT", 64, -14)
detalhe:SetWidth(385)
detalhe:SetJustifyH("LEFT")
detalhe:SetWordWrap(false)

local fila, mostrando = {}, false
local function Proximo()
  local a = table.remove(fila, 1)
  if not a then
    mostrando = false
    f:Hide()
    return
  end
  mostrando = true
  icone:SetTexture(a.icone)
  texto:SetText(a.titulo)
  detalhe:SetText(a.detalhe)
  f:Show()
  if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST) end
  C_Timer.After(6, Proximo)
end

local function Avisar(id, info, qtd, vinculado)
  local r = ns.Veredito.Avaliar(id, info, vinculado, C_Item.GetItemCount(id) or qtd)
  local tipo = S.Classificar({ vinculado = vinculado, qualidade = info.qualidade, leilao = r.leilao,
    vendedor = info.vendedor, qtd = qtd, minimo = S.Minimo(UnitLevel("player")) })
  if r.codigo == "equipar" then tipo = "equipar" end
  if not tipo then return end
  local nome = info.link .. (qtd > 1 and " x" .. qtd or "")
  local linha
  if tipo == "equipar" then
    linha = "Equipe! " .. r.motivo
  elseif tipo == "raro" then
    linha = "Item raro sem preço no scan. Confira no leilão antes de vender."
  else
    linha = ("Leilão %s, vendedor %s"):format(ns.Dinheiro(r.leilao * qtd), info.vendedor > 0 and ns.Dinheiro(info.vendedor * qtd) or "não compra")
    if r.versoes then linha = linha .. " (varia com o bônus)"
    elseif r.aVenda and r.aVenda <= 2 then linha = linha .. " (só " .. r.aVenda .. " à venda)"
    elseif r.quando and time() - r.quando > 86400 then linha = linha .. " (preço de " .. ns.Idade(r.quando) .. ")" end
  end
  ns.ultimo = { itemID = id, info = info, vinculado = vinculado }
  fila[#fila + 1] = { icone = info.icone, titulo = nome, detalhe = linha }
  ns.Diga(nome .. ": " .. linha .. (tipo == "equipar" and "" or " Para travar: /payday travar"))
  ns.Log(("aviso %s: item %d x%d"):format(tipo, id, qtd))
  if not mostrando then Proximo() end
end

---------------------------------------------------------------- perceber o saque
-- Compara a bolsa antes e depois, e só conta o que entrou logo após um saque.
-- Assim compra, correio, banco e fabricação não disparam o aviso.
local antes
local saqueAte = 0
local function Contar()
  local t = {}
  for bolsa = 0, 5 do
    for espaco = 1, C_Container.GetContainerNumSlots(bolsa) or 0 do
      local c = C_Container.GetContainerItemInfo(bolsa, espaco)
      if c and c.itemID then
        local e = t[c.itemID] or { n = 0, vinculado = true, link = c.hyperlink }
        e.n = e.n + (c.stackCount or 1)
        if not c.isBound then e.vinculado, e.link = false, c.hyperlink end
        t[c.itemID] = e
      end
    end
  end
  return t
end

-- Um item nunca visto pode demorar um instante para carregar.
local function Conferir(id, e, qtd, tentativa)
  local info = ns.InfoItem(e.link or id)
  if info then
    Avisar(id, info, qtd, e.vinculado)
  elseif tentativa < 5 then
    C_Timer.After(1, function() Conferir(id, e, qtd, tentativa + 1) end)
  end
end

for _, evento in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "LOOT_ITEM_ROLL_WON" }) do
  ns.Ouvir(evento, function() saqueAte = GetTime() + 3 end)
end

---------------------------------------------------------------- trava
-- Usa a trava do próprio jogo (C_Item.LockItem). Vale por personagem e por tipo de item.
local function Aplicar()
  if ns.Mercado.aberto or not C_Item.LockItem then return end
  for bolsa = 0, 5 do
    for espaco = 1, C_Container.GetContainerNumSlots(bolsa) or 0 do
      local c = C_Container.GetContainerItemInfo(bolsa, espaco)
      if c and ns.char.travados[c.itemID] and not c.isLocked then
        C_Item.LockItem(ItemLocation:CreateFromBagAndSlot(bolsa, espaco))
      end
    end
  end
end
local function Soltar(id) -- id nil = todos os que eu travei
  if not C_Item.UnlockItem then return end
  for bolsa = 0, 5 do
    for espaco = 1, C_Container.GetContainerNumSlots(bolsa) or 0 do
      local c = C_Container.GetContainerItemInfo(bolsa, espaco)
      if c and c.isLocked and (c.itemID == id or (not id and ns.char.travados[c.itemID])) then
        C_Item.UnlockItem(ItemLocation:CreateFromBagAndSlot(bolsa, espaco))
      end
    end
  end
end

function S.Travado(id) return ns.char.travados[id] and true or false end

-- Trava ou destrava o último item avisado ou selecionado.
function S.Travar()
  local a = ns.ultimo
  if not a then ns.Diga("selecione um item na bolsa primeiro.") return end
  if not C_Item.LockItem or not C_Item.UnlockItem then ns.Diga("esta versão do jogo não deixa travar itens.") return end
  if ns.char.travados[a.itemID] then
    ns.char.travados[a.itemID] = nil
    Soltar(a.itemID)
    ns.Diga(a.info.link .. " destravado.")
  else
    ns.char.travados[a.itemID] = true
    Aplicar()
    ns.Diga(a.info.link .. " travado. Repita o comando para destravar.")
  end
end

-- No leilão a trava sai, para dar para anunciar, e volta quando a janela fecha.
ns.Ouvir("AUCTION_HOUSE_SHOW", function()
  if not next(ns.char.travados) then return end
  Soltar()
  -- O painel já montou a lista com os itens ainda travados: monta de novo.
  C_Timer.After(0, function()
    if ns.Mercado.aberto and ns.Painel.quadro:IsShown() then ns.Painel.Recarregar() end
  end)
end)
ns.Ouvir("AUCTION_HOUSE_CLOSED", function() C_Timer.After(0.5, Aplicar) end)

ns.Ouvir("BAG_UPDATE_DELAYED", function()
  if not antes then return end
  local agora = Contar()
  if ns.db.opcoes.aviso ~= "desligado" and GetTime() <= saqueAte then
    for id, e in pairs(agora) do
      local entrou = e.n - (antes[id] and antes[id].n or 0)
      if entrou > 0 then Conferir(id, e, entrou, 1) end
    end
  end
  antes = agora
  Aplicar()
end)
-- Ao entrar no mundo a bolsa enche aos poucos: espera assentar antes de comparar.
ns.Ouvir("PLAYER_ENTERING_WORLD", function()
  antes = nil
  C_Timer.After(3, function()
    antes = Contar()
    Aplicar()
  end)
end)
