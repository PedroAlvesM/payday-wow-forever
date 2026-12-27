-- Jogo de mentira: só o suficiente para exercitar o Payday fora do WoW.
local S = { eventos = {}, timers = {}, agora = 1000, falas = {}, binds = {}, quadros = {}, posts = {}, buscas = {}, quadrosEvt = {} }
local G = {}
S.G = G
local function nada() end
local function novoQuadro(tipo, nome)
  local q = { scripts = {}, visivel = true, texto = "" }
  local mt = { __index = function(_, k)
    if type(k) == "string" and k:match("^[A-Z]") then return nada end
  end }
  function q:SetScript(k, f) self.scripts[k] = f end
  function q:RegisterEvent(e) S.eventos[e] = S.eventos[e] or {} table.insert(S.eventos[e], self) end
  function q:Show() if not self.visivel then self.visivel = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
  function q:Hide() if self.visivel then self.visivel = false if self.scripts.OnHide then self.scripts.OnHide(self) end end end
  function q:SetShown(v) if v then self:Show() else self:Hide() end end
  function q:IsShown() return self.visivel end
  function q:SetText(t) self.texto = t end
  function q:CreateFontString() local t = novoQuadro() S.textos = S.textos or {} table.insert(S.textos, t) return t end
  function q:CreateTexture() return novoQuadro() end
  setmetatable(q, mt)
  if nome then S.quadros[nome] = q end
  return q
end
function S.evento(e, ...) for _, q in ipairs(S.eventos[e] or {}) do q.scripts.OnEvent(q, e, ...) end end
function S.passar(seg)
  local fim = S.agora + seg
  while true do
    local melhor
    for i, t in ipairs(S.timers) do if t.em <= fim and (not melhor or t.em < S.timers[melhor].em) then melhor = i end end
    if not melhor then break end
    local t = table.remove(S.timers, melhor)
    if t.em > S.agora then S.agora = t.em end
    t.fn()
  end
  S.agora = fim
end
function S.apertar(tecla) -- só funciona se o addon pegou o botão
  local alvo = S.binds[tecla]
  if not alvo then return false end
  S.quadros[alvo].scripts.OnClick(S.quadros[alvo])
  return true
end
function S.tela() local t = {} for _, x in ipairs(S.textos) do if x.visivel and x.texto and x.texto ~= "" then t[#t+1] = x.texto end end return table.concat(t, "\n") end

G.UIParent, G.GameTooltip, G.ItemRefTooltip = {}, { linhas = {} }, {}
function G.GameTooltip:AddLine(t) table.insert(self.linhas, t) end
function G.GameTooltip:AddDoubleLine(a, b) table.insert(self.linhas, a .. ": " .. b) end
G.CreateFrame = novoQuadro
G.print = function(t) table.insert(S.falas, t) end
G.GetTime = function() return S.agora end
G.time = function() return (S.salto or 0) + 1700000000 + math.floor(S.agora) end
G.date = function() return "01/01 00:00:00 " end
G.C_Timer = { After = function(s, fn) table.insert(S.timers, { em = S.agora + s, fn = fn }) end }
S.combate = false
G.InCombatLockdown = function() return S.combate end
G.UnitLevel = function() return 16 end
G.UnitFactionGroup = function() return "Horde" end
G.GetCurrentRegion = function() return 1 end
G.GetMoney = function() return S.dinheiro or 100000 end
G.GetBuildInfo = function() return "1.60.1", "71619", "", 16001 end
G.issecretvalue = function() return false end
S.controle = true
G.InputUtil = { IsGamepadUIEnabled = function() return S.controle end }
G.SetOverrideBindingClick = function(_, _, k, n) assert(not S.combate, "atalho em combate") S.binds[k] = n end
G.ClearOverrideBindings = function() assert(not S.combate, "atalho em combate") S.binds = {} end
G.SlashCmdList = {}
G.SOUNDKIT = { UI_EPICLOOT_TOAST = 1 }
G.PlaySound = function() S.sons = (S.sons or 0) + 1 end
G.Enum = { GameRule = {}, TooltipDataType = { Item = 0 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 },
  AuctionHouseNotification = { BidPlaced = 0, AuctionWon = 2 }, AuctionHouseFilter = { UsableOnly = 2 }, AuctionHouseSortOrder = { Price = 0, Bid = 3, Buyout = 4 }, TradeskillRelativeDifficulty = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 } }
G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) S.dica = fn end }
G.ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { b = b, s = s } end }

-- itens: id -> { nome, qualidade, vendedor, classe, sub, commodity }
S.itens = {
  [2589] = { "Tecido de Linho", 1, 13, 7, 5, true }, [2447] = { "Botão-da-paz", 1, 10, 7, 9, true },
  [2770] = { "Minério de Cobre", 1, 5, 7, 7, true }, [900] = { "Machado do Urso", 2, 500, 2, 1 },
  [901] = { "Lixo Cinza", 0, 90, 15, 0 }, [902] = { "Carta de Missão", 1, 0, 12, 0 }, [5175] = { "Totem da Terra", 1, 0, 0, 0 },
  [904] = { "Anel Raro", 3, 300, 4, 0 },
  [910] = { "Maça Velha", 1, 50, 2, 4, loc = "INVTYPE_WEAPON", st = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5 } },
  [911] = { "Maça Boa", 2, 200, 2, 4, loc = "INVTYPE_WEAPON", nivel = 14, st = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 8 } },
  [912] = { "Machadão", 2, 200, 2, 1, loc = "INVTYPE_2HWEAPON", nivel = 14, st = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } },
  [913] = { "Escudo", 1, 50, 4, 6, loc = "INVTYPE_SHIELD", st = { RESISTANCE0_NAME = 300, ITEM_MOD_STAMINA_SHORT = 2 } },
  [914] = { "Anel de Força", 2, 100, 4, 0, loc = "INVTYPE_FINGER", nivel = 10, st = { ITEM_MOD_STRENGTH_SHORT = 3 } },
  [915] = { "Anel de Intelecto", 2, 100, 4, 0, loc = "INVTYPE_FINGER", nivel = 10, st = { ITEM_MOD_INTELLECT_SHORT = 4 } },
  [916] = { "Botas do Futuro", 2, 100, 4, 2, loc = "INVTYPE_FEET", nivel = 20, st = { ITEM_MOD_AGILITY_SHORT = 9 } },
  [917] = { "Espada Proibida", 2, 100, 2, 7, loc = "INVTYPE_WEAPON", st = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 }, proibido = true },
  [918] = { "Peitoral Verde", 2, 100, 4, 2, loc = "INVTYPE_CHEST", nivel = 15, st = {} },
  [903] = { "Água", 1, 25, 0, 5, true },
}
S.bolsa, S.compras = {}, {}
local function link(id) return "|cff|Hitem:" .. id .. "|h[" .. S.itens[id][1] .. "]|h|r" end
S.link = link
local function idDe(x) return type(x) == "number" and x or tonumber(x:match("item:(%d+)")) end
G.UnitGUID = function() return 'eu' end
G.C_Item = {
  GetItemInfoInstant = function(id) local i = S.itens[id] return id, '', '', i.loc or '', 134, i[4], i[5] end,
  GetItemInfo = function(x) if type(x) == 'string' and not x:find('item:') then return nil end local id = idDe(x) local i = S.itens[id] if not i then return nil end
    return i[1], link(id), i[2], 1, i.nivel or 1, "", "", 20, i.loc or "", 134, i[3], i[4], i[5], 0 end,
  GetItemStats = function(l) local id = idDe(l) if S.semDados then return nil end return S.bonus and S.bonus[l] or S.itens[id].st or {} end,
  GetItemCount = function(id) local n = 0 for _, e in pairs(S.bolsa) do if e.id == id then n = n + e.n end end return n end,
  LockItem = function(l) S.bolsa[l.s].travado = true end, UnlockItem = function(l) S.bolsa[l.s].travado = nil end,
  DoesItemExist = function(l) return S.bolsa[l.s] ~= nil end,
}
G.C_Container = {
  GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
  GetContainerItemInfo = function(b, s) local e = S.bolsa[s] if b ~= 0 or not e then return nil end
    return { itemID = e.id, hyperlink = link(e.id), stackCount = e.n, quality = S.itens[e.id][2], isBound = e.preso or false, isLocked = e.travado or false } end,
}
S.prof = {}
G.C_SkillInfo = { GetSkillLineInfoByID = function(id) return S.prof[id] end }
S.receitas = {}
S.usado = {}
G.GetInventoryItemLink = function(_, e) return S.usado[e] and link(S.usado[e]) end
G.GetInventoryItemID = function(_, e) return S.usado[e] end
S.classe = "SHAMAN"
G.UnitClass = function() return S.classe, S.classe end
G.C_PlayerInfo = { CanUseItem = function(id) return not S.itens[id].proibido end }
S.pontos = { 0, 0, 0 }
G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end, GetCombatConfigIDForSpecGroup = function() return 9 end }
G.C_Traits = {
  GetConfigInfo = function() return { treeIDs = { 77 } } end,
  GetGroupDisplayInfoByTreeID = function() return { { groupID = 30, orderIndex = 2, displayName = "Restauração" }, { groupID = 10, orderIndex = 0, displayName = "Elemental" }, { groupID = 20, orderIndex = 1, displayName = "Aperfeiçoamento" } } end,
  GetGroupCurrencyInfo = function() local t = {} for i = 1, 3 do t[i] = { traitNodeGroupID = i * 10, currencyInfos = { { spent = S.pontos[i] } } } end return t end,
}
G.C_TradeSkillUI = {
  GetBaseProfessionInfo = function() return { professionID = S.janela } end,
  GetAllRecipeIDs = function() local t = {} for id in pairs(S.receitas) do t[#t+1] = id end return t end,
  GetRecipeInfo = function(id) return S.receitas[id] end,
  GetRecipeSchematic = function(id) local r = {} for _, m in ipairs(S.receitas[id].mats) do r[#r+1] = { reagents = { { itemID = m } } } end return { reagentSlotSchematics = r } end,
}

-- correio: { nome, valor, qtd, dias, dinheiro, deposito, taxa, tipo }
S.correio = {}
G.GetInboxNumItems = function() return #S.correio end
G.GetInboxInvoiceInfo = function(i) local m = S.correio[i] return m.tipo or "seller", m[1], "x", m[2], 0, m[6], m[7], 0, 0, 0, m[3] end
G.GetInboxHeaderInfo = function(i) local m = S.correio[i] return "", "", "", "", m[5], 0, m[4] end

-- leilão
S.pronto, S.paginas, S.faixas = true, {}, {}
local function chave(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
S.chave = chave
G.C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return S.pronto end,
  FavoritesAreAvailable = function() return true end, IsFavoriteItem = function(k) return S.fav == k.itemID end,
  SetFavoriteItem = function(k, v) S.fav = v and k.itemID or nil end,
  SendBrowseQuery = function(q) S.consulta = q S.pagina = 1 S.mandou = "browse" end,
  RequestMoreBrowseResults = function() S.pagina = S.pagina + 1 S.mandou = "mais" end,
  HasFullBrowseResults = function() return S.pagina >= #S.paginas end,
  GetBrowseResults = function() return S.paginas[1] end,
  MakeItemKey = chave,
  GetItemKeyInfo = function(k) return { isCommodity = S.itens[k.itemID][6] or false } end,
  GetTimeLeftBandInfo = function() return 0, 1800 end,
  StartCommoditiesPurchase = function(id, q) S.cotou = { id, q } end, CancelCommoditiesPurchase = function() S.cancelou = (S.cancelou or 0) + 1 end,
  ConfirmCommoditiesPurchase = function(id, q) S.compras[#S.compras+1] = { id, q } end, GetQuoteDurationRemaining = function() return S.cotacao or 30 end,
  PlaceBid = function(id, v) S.compras[#S.compras+1] = { id, v } end,
  GetItemKeyFromItem = function(l) return chave(S.bolsa[l.s].id) end,
  GetItemCommodityStatus = function(l) return S.itens[S.bolsa[l.s].id][6] and 2 or 1 end,
  SendSearchQuery = function(k) S.buscas[#S.buscas+1] = k.itemID end,
  SendSellSearchQuery = function(k) S.buscas[#S.buscas+1] = k.itemID end,
  HasSearchResults = function() return S.temResultado or false end,
  GetNumCommoditySearchResults = function(id) return #(S.faixas[id] or {}) end,
  GetCommoditySearchResultInfo = function(id, i) local f = S.faixas[id][i] return { unitPrice = f[1], quantity = f[2], containsOwnerItem = f[3] } end,
  GetNumItemSearchResults = function(k) return #(S.faixas[k.itemID] or {}) end,
  GetItemSearchResultInfo = function(k, i) local f = S.faixas[k.itemID][i] return { auctionID = f.id or i, minBid = f.lance, bidder = f.quem, timeLeft = f.tempo, buyoutAmount = f[1], quantity = f[2], containsOwnerItem = f[3], itemLink = f[4] or link(k.itemID) } end,
  CalculateItemDeposit = function() return 30 end, CalculateCommodityDeposit = function(_, _, q) return q end,
  GetAvailablePostCount = function(l) return G.C_Item.GetItemCount(S.bolsa[l.s].id) end,
  IsSellItemValid = function(l) return not S.bolsa[l.s].preso end,
  SupportsCopperValues = function() return true end,
  PostItem = function(l, d, q, lance, p) S.posts[#S.posts+1] = { S.bolsa[l.s].id, d, q, p, lance } return S.pedeConfirmar end,
  PostCommodity = function(l, d, q, p) S.posts[#S.posts+1] = { S.bolsa[l.s].id, d, q, p } return S.pedeConfirmar end,
  ConfirmPostCommodity = function(l, d, q, p) S.posts[#S.posts+1] = { "confirmado", d, q, p } end,
  ConfirmPostItem = function(l, d, q, _, p) S.posts[#S.posts+1] = { "confirmado", d, q, p } end,
}
return S
