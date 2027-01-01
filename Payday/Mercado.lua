-- Preços do leilão: varredura completa e consulta ao vivo de um item.
local _, ns = ...
local M = {}
ns.Mercado = M

M.TAXA = 0.05 -- leilão da facção (fonte: web; conferir no correio da primeira venda)
M.aberto = false

-- Um mercado por região, facção e tipo de servidor. O Forever não informa o nome do reino.
function M.Chave()
  if M._chave then return M._chave end
  local faccao = UnitFactionGroup("player") or "?"
  local partes = { tostring(GetCurrentRegion and GetCurrentRegion() or 0), faccao }
  if C_GameRules and C_GameRules.IsGameRuleActive and Enum.GameRule then
    for _, regra in ipairs({ "HardcoreRuleset", "PvPRuleset", "RPRuleset" }) do
      local id = Enum.GameRule[regra]
      if id and C_GameRules.IsGameRuleActive(id) then partes[#partes + 1] = regra end
    end
  end
  local chave = table.concat(partes, "-")
  if faccao ~= "?" then M._chave = chave end
  return chave
end

function M.Dados()
  local k = M.Chave()
  local d = ns.db.mercados[k]
  if not d then
    d = { preco = {}, qtd = {}, versoes = {} }
    ns.db.mercados[k] = d
  end
  return d
end

-- preço unitário, quantidade à venda, quando foi visto, se há versões com bônus diferentes
function M.Preco(itemID)
  local d = M.Dados()
  return d.preco[itemID], d.qtd[itemID], d.quando, d.versoes[itemID]
end

-- O servidor aceita um pedido por vez. Só o pedido mais novo de cada tipo espera a vez.
local espera = {}
local function QuandoLivre(tipo, fn)
  if C_AuctionHouse.IsThrottledMessageSystemReady() then
    espera[tipo] = nil
    fn()
  else
    espera[tipo] = fn
  end
end
M.QuandoLivre = QuandoLivre
function M.SoltarVez(tipo) espera[tipo] = nil end
ns.Ouvir("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  for _, tipo in ipairs({ "compra", "varredura", "consulta", "achados", "ofertas", "anuncios" }) do
    local fn = espera[tipo]
    if fn then
      espera[tipo] = nil
      fn()
      return
    end
  end
end)

---------------------------------------------------------------- varredura
-- Usa a lista de navegação (SendBrowseQuery): uma linha por item, com o menor preço.
-- Não tem o limite de ~15 min do ReplicateItems.
local varredura
M.aoMudar = function() end

function M.Varrendo() return varredura end

local function Contar(v, resultados)
  for _, r in ipairs(resultados) do
    local id, preco, qtd = r.itemKey.itemID, r.minPrice, r.totalQuantity
    if preco and preco > 0 and qtd and qtd > 0 then
      if not v.preco[id] then
        v.itens = v.itens + 1
        v.preco[id], v.qtd[id] = preco, qtd
      else
        v.preco[id] = math.min(v.preco[id], preco)
        v.qtd[id] = v.qtd[id] + qtd
        v.versoes[id] = true
      end
    end
  end
end

local function Encerrar(completa, motivo)
  local v = varredura
  if not v then return end
  varredura = nil
  espera.varredura = nil
  local d = M.Dados()
  if completa then
    ns.Vendas.AoEscanear(d, v)
    ns.Ofertas.AoEscanear(d, v)
    d.preco, d.qtd, d.versoes, d.quando = v.preco, v.qtd, v.versoes, time()
    M.EsquecerVivos()
    ns.Diga(("scan pronto: %d itens com preço, em %d s."):format(v.itens, GetTime() - v.inicio))
  else
    -- Interrompida: aproveita o que chegou, sem apagar os preços antigos.
    d.completo = nil -- a quantidade ficou misturada: não serve para medir vendas
    for id, preco in pairs(v.preco) do
      d.preco[id], d.qtd[id], d.versoes[id] = preco, v.qtd[id], v.versoes[id]
    end
    ns.Diga(("scan interrompido (%s). Guardei %d itens; os outros preços continuam os de antes."):format(motivo, v.itens))
  end
  ns.Log(("scan %s: %d itens, %d paginas, %.1f s"):format(completa and "completo" or motivo, v.itens, v.paginas, GetTime() - v.inicio))
  M.aoMudar("varredura")
end

local function Vigiar(v)
  v.passo = v.passo + 1
  local passo = v.passo
  C_Timer.After(45, function()
    if varredura == v and v.passo == passo then Encerrar(false, "o leilão parou de responder") end
  end)
end

local function Proxima(v)
  if varredura ~= v then return end
  v.paginas = v.paginas + 1
  if C_AuctionHouse.HasFullBrowseResults() then
    Encerrar(true)
  else
    Vigiar(v)
    QuandoLivre("varredura", function()
      if varredura == v then C_AuctionHouse.RequestMoreBrowseResults() end
    end)
    M.aoMudar("progresso")
  end
end

function M.Escanear()
  if not M.aberto then
    ns.Diga("abra o leilão primeiro, falando com o leiloeiro.")
    return false
  end
  if varredura then
    ns.Diga(("scan em andamento: %d itens até agora."):format(varredura.itens))
    return false
  end
  if ns.Achados.Procurando() then
    ns.Diga("espere a busca de achados terminar.")
    return false
  end
  if ns.Ofertas.Comprando() or ns.Anuncios.Retirando() then return false end
  ns.Ofertas.Parar()
  ns.Anuncios.Parar()
  local v = { preco = {}, qtd = {}, versoes = {}, itens = 0, paginas = 0, passo = 0, inicio = GetTime() }
  varredura = v
  ns.Diga("escaneando o leilão. Fique com a janela aberta até terminar.")
  Vigiar(v)
  QuandoLivre("varredura", function()
    if varredura ~= v then return end
    v.pedida = true
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
  end)
  M.aoMudar("progresso")
  return true
end

ns.Ouvir("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
  local v = varredura
  -- Este evento também dispara em buscas de um item só; vale apenas a primeira página do scan.
  if not v or not v.pedida or v.paginas > 0 then return end
  Contar(v, C_AuctionHouse.GetBrowseResults())
  Proxima(v)
end)
ns.Ouvir("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(novos)
  local v = varredura
  if not v or v.paginas == 0 then return end
  Contar(v, novos)
  Proxima(v)
end)
ns.Ouvir("AUCTION_HOUSE_BROWSE_FAILURE", function()
  if varredura then Encerrar(false, "o leilão recusou a busca") end
end)

---------------------------------------------------------------- consulta ao vivo
-- Primeira quantidade grande: vale deixar passar os poucos mais baratos e ficar logo abaixo dela.
-- "Poucos" = até 5% de tudo à venda (e, sabendo quanto vende, até o que sai em meio dia).
-- "Grande" = pelo menos 10 vezes os que ficam na frente. Nunca acima do preço do terço mais barato.
-- Devolve o preço dela, quantos ficam na frente e quantos há nela; nil = siga o menor.
local POUCOS, GRANDE = 0.05, 10
function M.Poucos(frente, grande, total, dia)
  return frente <= math.min(total * POUCOS, dia and dia / 2 or math.huge) and grande >= frente * GRANDE
end
function M.Parede(faixas, dia)
  local grupos, total = {}, 0
  for _, f in ipairs(faixas) do
    local n, g = f.vezes or f.qtd or 1, grupos[#grupos]
    total = total + n
    if g and g.preco == f.preco then g.qtd, g.meu = g.qtd + n, g.meu or f.meu
    else grupos[#grupos + 1] = { preco = f.preco, qtd = n, meu = f.meu } end
  end
  local limite = math.min(total * POUCOS, dia and dia / 2 or math.huge)
  local frente, achei, antes = 0, nil, 0
  for i, g in ipairs(grupos) do
    if frente > limite or frente > total / 3 then break end
    if i > 1 and g.qtd >= frente * GRANDE then achei, antes = g, frente end
    frente = frente + g.qtd
  end
  if achei then return achei.preco, antes, achei.qtd, achei.meu end
end

-- faixas: lista { preco, qtd, meu } do mais barato para o mais caro. dia: quantos vendem por dia, se sei.
-- Regra: 1 cobre abaixo da primeira quantidade grande ou, sem ela, do menor anúncio, sem competir
-- comigo mesmo, ignorando um anúncio perdido por menos da metade do preço dos demais.
-- Devolve preço, total, quantos ficam na frente, se é meu e quantos há na quantidade grande.
function M.Sugerir(faixas, dia)
  local total = 0
  for _, f in ipairs(faixas) do total = total + f.qtd end
  if total == 0 then return nil end

  local referencia, soma = nil, 0
  for _, f in ipairs(faixas) do
    soma = soma + f.qtd
    if soma > total / 3 then referencia = f.preco break end
  end
  local base, ignorado = faixas[1], 0
  for _, f in ipairs(faixas) do
    if f.preco >= referencia / 2 or ignorado + f.qtd > math.max(1, total * 0.05) then
      base = f
      break
    end
    ignorado = ignorado + f.qtd
  end
  local parede, frente, qtd, meu = M.Parede(faixas, dia)
  if parede and parede > base.preco then return meu and parede or parede - 1, total, frente, meu, qtd end
  local preco = base.meu and base.preco or math.max(1, base.preco - 1)
  return preco, total, ignorado, base.meu
end

local consulta
function M.Consultando() return consulta ~= nil end

-- O jogo manda os anúncios em páginas, do mais barato para o mais caro: sem todas, a mediana e o maior são "pelo menos".
function M.Completo(commodity, itemID, itemKey)
  if commodity then return C_AuctionHouse.HasFullCommoditySearchResults(itemID) end
  return C_AuctionHouse.HasFullItemSearchResults(itemKey)
end

-- Menor, mediana, maior e sugerido de cada item da bolsa, da última consulta. O scan só traz o menor.
local RECONFERIR = 600
local vivo = {}
local function ChaveViva(id, equipavel, link) return equipavel and id .. ":" .. ((link or ""):match("%[(.-)%]") or "") or id end
function M.Vivo(g) return vivo[ChaveViva(g.itemID, g.info.equipavel, g.link)] end
function M.FaltaConferir(g)
  local v = M.Vivo(g)
  return not v or GetTime() - v.quando > RECONFERIR
end

function M.EsquecerVivos() vivo = {} end

local function LerFaixas(q)
  local faixas = {}
  if q.commodity then
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(q.itemID) do
      local r = C_AuctionHouse.GetCommoditySearchResultInfo(q.itemID, i)
      if r then faixas[#faixas + 1] = { preco = r.unitPrice, qtd = r.quantity, meu = r.containsOwnerItem or r.containsAccountItem } end
    end
  else
    local iguais = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(q.itemKey) do
      local r = C_AuctionHouse.GetItemSearchResultInfo(q.itemKey, i)
      if r and r.buyoutAmount and r.buyoutAmount > 0 then
        local f = { preco = r.buyoutAmount, qtd = r.quantity, meu = r.containsOwnerItem or r.containsAccountItem }
        faixas[#faixas + 1] = f
        -- Equipamento com o mesmo bônus tem o mesmo nome completo.
        local nome = r.itemLink and r.itemLink:match("%[(.-)%]")
        if nome and nome == q.nome then iguais[#iguais + 1] = f end
      end
    end
    if #iguais > 0 then faixas = iguais end
  end
  table.sort(faixas, function(a, b) return a.preco < b.preco end)
  return faixas
end

-- O preço do meio, contando unidades: metade do que está à venda custa isso ou menos.
function M.Mediana(faixas)
  local total, soma = 0, 0
  for _, f in ipairs(faixas) do total = total + f.qtd end
  for _, f in ipairs(faixas) do
    soma = soma + f.qtd
    if soma * 2 >= total then return f.preco end
  end
end

local function Responder(q, falhou)
  if consulta ~= q then return end
  consulta = nil
  espera.consulta = nil
  if falhou then
    if vivo[q.viva] then vivo[q.viva].quando = GetTime() else vivo[q.viva] = { quando = GetTime(), falhou = true } end
    q.retorno({ falhou = true })
    return
  end
  local faixas = LerFaixas(q)
  -- O preço visto agora fica salvo, sem precisar de outro scan. Com versões diferentes, não dá para misturar.
  local d = M.Dados()
  if faixas[1] and not d.versoes[q.itemID] and not q.equipavel then d.preco[q.itemID] = faixas[1].preco end
  local preco, total, ignorado, meu, parede = M.Sugerir(faixas, ns.Vendas.PorDia(q.itemID))
  vivo[q.viva] = { quando = GetTime(), menor = faixas[1] and faixas[1].preco, sugerido = preco, mediana = M.Mediana(faixas), maior = faixas[1] and faixas[#faixas].preco,
    mais = not M.Completo(q.commodity, q.itemID, q.itemKey) or nil }
  q.retorno({ preco = preco, total = total or 0, ignorado = ignorado or 0, meu = meu, parede = parede })
end

-- Consulta os anúncios atuais de um grupo da bolsa. Só a consulta mais nova vale.
function M.Consultar(g, loc, retorno)
  local q = { itemID = g.itemID, nome = (g.link or ""):match("%[(.-)%]"), retorno = retorno, equipavel = g.info.equipavel,
    viva = ChaveViva(g.itemID, g.info.equipavel, g.link) }
  q.commodity = C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity
  if g.info.equipavel then
    q.itemKey = C_AuctionHouse.MakeItemKey(g.itemID) -- sem nível nem bônus, como a aba Vender da Blizzard
  else
    q.itemKey = C_AuctionHouse.GetItemKeyFromItem(loc)
  end
  consulta = q
  QuandoLivre("consulta", function()
    if consulta ~= q then return end
    q.enviada = true
    local ordem = Enum.AuctionHouseSortOrder
    if q.commodity then
      C_AuctionHouse.SendSearchQuery(q.itemKey, {}, false)
    else
      local sorts = { { sortOrder = ordem.Buyout, reverseSort = false }, { sortOrder = ordem.Bid, reverseSort = false } }
      if g.info.equipavel then
        C_AuctionHouse.SendSellSearchQuery(q.itemKey, sorts, false)
      else
        C_AuctionHouse.SendSearchQuery(q.itemKey, sorts, false)
      end
    end
  end)
  -- Se a resposta não mudou desde a última busca, o evento pode não vir.
  C_Timer.After(4, function()
    if consulta == q and q.enviada and C_AuctionHouse.HasSearchResults(q.itemKey) then Responder(q) end
  end)
  C_Timer.After(12, function() Responder(q, true) end)
end

function M.CancelarConsulta()
  consulta = nil
  espera.consulta = nil
end

ns.Ouvir("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  local q = consulta
  if q and q.enviada and q.commodity and q.itemID == itemID then Responder(q) end
end)
ns.Ouvir("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  local q = consulta
  if q and q.enviada and not q.commodity and itemKey and q.itemID == itemKey.itemID then Responder(q) end
end)

---------------------------------------------------------------- abrir e fechar
ns.Ouvir("AUCTION_HOUSE_SHOW", function()
  M.aberto = true
  M.aoMudar("abriu")
end)
ns.Ouvir("AUCTION_HOUSE_CLOSED", function()
  if not M.aberto then return end -- o jogo costuma mandar este evento duas vezes
  M.aberto = false
  Encerrar(false, "a janela do leilão fechou")
  ns.Achados.Parar()
  ns.Ofertas.Fechou()
  ns.Anuncios.Fechou()
  M.CancelarConsulta()
  M.aoMudar("fechou")
end)
