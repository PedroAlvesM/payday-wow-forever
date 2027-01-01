-- Achados: equipamento à venda que é melhor que o seu e cabe no bolso.
-- 1) pede ao leilão só o que você pode usar, perto do seu nível; 2) escolhe os mais promissores;
-- 3) confere cada um ao vivo, porque o bônus muda de anúncio para anúncio.
local _, ns = ...
local A = { lista = {} }
ns.Achados = A

local CONFERIR, MOSTRAR, NIVEIS = 25, 12, 12
local busca -- a procura em andamento

-- Teto por item: parte do seu dinheiro, para um achado não levar tudo.
function A.Teto() return math.floor(GetMoney() * ns.db.opcoes.teto / 100) end

-- Custo-benefício: ganho por preço. A base evita que um item de 1 cobre com ganho mínimo fique em primeiro.
function A.Nota(ganho, preco, nivel) return ganho / (preco + nivel * 100) end

function A.Procurando() return busca end

local function Fim(texto)
  busca = nil
  ns.Mercado.SoltarVez("achados")
  A.mensagem = texto
  ns.Log("achados: " .. #A.lista .. " | " .. (texto or "ok"))
  ns.Painel.AchadosMudou()
end

---------------------------------------------------------------- etapa 3: conferir ao vivo
local function LerAnuncios(b, c)
  local melhor
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(c.chaveBusca) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(c.chaveBusca, i)
    if r and r.buyoutAmount and r.buyoutAmount > 0 and r.buyoutAmount <= b.teto and r.itemLink
      and not r.containsOwnerItem and not r.containsAccountItem then
      local info = ns.InfoItem(r.itemLink)
      local m = info and ns.Equipamento.Comparar(c.id, r.itemLink, info)
      if m then
        local nota = A.Nota(m.ganho, r.buyoutAmount, b.nivel)
        if not melhor or nota > melhor.nota then
          melhor = { chave = "achado:" .. c.id, itemID = c.id, itemKey = c.itemKey, link = r.itemLink, info = info,
            total = 1, preco = r.buyoutAmount, melhora = m, nota = nota }
        end
      end
    end
  end
  return melhor
end

local function Terminar(b)
  table.sort(b.achados, function(x, y)
    if x.nota ~= y.nota then return x.nota > y.nota end
    return x.itemID < y.itemID
  end)
  local porEspaco, lista = {}, {}
  for _, a in ipairs(b.achados) do
    local e = a.melhora.espaco
    porEspaco[e] = (porEspaco[e] or 0) + 1
    if porEspaco[e] <= 2 and #lista < MOSTRAR then lista[#lista + 1] = a end
  end
  A.lista, A.quando = lista, time()
  Fim(#lista == 0 and ("Nada melhor que o seu por até " .. ns.Dinheiro(b.teto) .. ".") or nil)
end

local Proximo
local function Responder(b, c)
  if busca ~= b or b.atual ~= c then return end
  b.atual = nil
  local a = LerAnuncios(b, c)
  if a then b.achados[#b.achados + 1] = a end
  Proximo(b)
end
function Proximo(b)
  if busca ~= b then return end
  local c = table.remove(b.fila, 1)
  if not c then return Terminar(b) end
  b.feitos = b.feitos + 1
  b.atual = c
  c.chaveBusca = C_AuctionHouse.MakeItemKey(c.id)
  ns.Painel.Desenhar()
  ns.Mercado.QuandoLivre("achados", function()
    if busca ~= b or b.atual ~= c then return end
    c.enviada = true
    C_AuctionHouse.SendSellSearchQuery(c.chaveBusca, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
  end)
  C_Timer.After(8, function() Responder(b, c) end) -- sem resposta: usa o que houver e segue
end
ns.Ouvir("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  local b = busca
  local c = b and b.atual
  if c and c.enviada and itemKey and itemKey.itemID == c.id then Responder(b, c) end
end)

---------------------------------------------------------------- etapa 2: escolher os promissores
local function Escolher(b, tentativa)
  if busca ~= b then return end
  local falta = 0
  for _, c in pairs(b.itens) do
    if not c.info then
      c.info = ns.InfoItem(c.id)
      if not c.info then falta = falta + 1 end
    end
  end
  if falta > 0 and tentativa < 12 then
    C_Timer.After(0.5, function() Escolher(b, tentativa + 1) end)
    return
  end
  local fila = {}
  for _, c in pairs(b.itens) do
    local info = c.info
    if info and info.equipavel and ns.Equipamento.ESPACOS[info.equipLoc] and ns.Equipamento.PodeUsar(c.id, info) then
      local m = ns.Equipamento.Comparar(c.id, info.link, info)
      local ganho = m and m.ganho or 0
      -- Item verde costuma ter bônus que só aparece no anúncio: entra com uma estimativa.
      if info.qualidade >= 2 then ganho = math.max(ganho, info.nivelMin * 0.3) end
      if ganho > 0 then
        c.nota = A.Nota(ganho, c.preco, b.nivel)
        fila[#fila + 1] = c
      end
    end
  end
  table.sort(fila, function(x, y)
    if x.nota ~= y.nota then return x.nota > y.nota end
    return x.id < y.id
  end)
  while #fila > CONFERIR do table.remove(fila) end
  b.fila, b.total = fila, #fila
  Proximo(b)
end

---------------------------------------------------------------- etapa 1: lista do leilão
local function Juntar(b, resultados)
  for _, r in ipairs(resultados) do
    local id = r.itemKey.itemID
    if r.minPrice and r.minPrice > 0 and r.minPrice <= b.teto and (r.totalQuantity or 0) > 0 then
      local c = b.itens[id]
      if not c or r.minPrice < c.preco then b.itens[id] = { id = id, preco = r.minPrice, itemKey = r.itemKey } end
    end
  end
end
local function Pagina(b)
  b.paginas = b.paginas + 1
  if C_AuctionHouse.HasFullBrowseResults() or b.paginas >= 20 then
    b.etapa = "escolher"
    return Escolher(b, 1)
  end
  ns.Mercado.QuandoLivre("achados", function()
    if busca == b then C_AuctionHouse.RequestMoreBrowseResults() end
  end)
end
ns.Ouvir("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
  local b = busca
  if not b or b.etapa ~= "lista" or not b.pedida or b.paginas > 0 then return end
  Juntar(b, C_AuctionHouse.GetBrowseResults())
  Pagina(b)
end)
ns.Ouvir("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(novos)
  local b = busca
  if not b or b.etapa ~= "lista" or b.paginas == 0 then return end
  Juntar(b, novos)
  Pagina(b)
end)
ns.Ouvir("AUCTION_HOUSE_BROWSE_FAILURE", function()
  if busca and busca.etapa == "lista" then Fim("O leilão recusou a busca. Tente de novo.") end
end)

function A.Procurar()
  if not ns.Mercado.aberto then
    ns.Diga("abra o leilão primeiro, falando com o leiloeiro.")
    return
  end
  if busca then return end
  if ns.Mercado.Varrendo() then
    A.mensagem = "Espere o scan terminar."
    ns.Painel.Desenhar()
    return
  end
  if not ns.Equipamento.Perfil() then
    A.mensagem = "Ainda não conheço a sua classe."
    ns.Painel.Desenhar()
    return
  end
  ns.Mercado.CancelarConsulta()
  local nivel = UnitLevel("player")
  local b = { etapa = "lista", itens = {}, achados = {}, fila = {}, paginas = 0, feitos = 0, nivel = nivel, teto = A.Teto() }
  busca = b
  A.lista, A.mensagem = {}, nil
  ns.Mercado.QuandoLivre("achados", function()
    if busca ~= b then return end
    b.pedida = true
    C_AuctionHouse.SendBrowseQuery({
      searchString = "", sorts = {}, minLevel = math.max(1, nivel - NIVEIS), maxLevel = nivel,
      filters = { Enum.AuctionHouseFilter.UsableOnly }, itemClassFilters = { { classID = 2 }, { classID = 4 } },
    })
  end)
  C_Timer.After(60, function()
    if busca == b and b.etapa == "lista" then Fim("O leilão parou de responder. Tente de novo.") end
  end)
  ns.Painel.AchadosMudou()
end

function A.Parar()
  if busca then Fim("Busca interrompida.") end
end

function A.Situacao()
  local b = busca
  if not b then return A.quando and ("procurei " .. ns.Idade(A.quando)) or "" end
  if b.etapa == "lista" then return "lendo o leilão..." end
  return b.total and ("conferindo %d de %d"):format(b.feitos, b.total) or "escolhendo os melhores..."
end

function A.Detalhe(a)
  local t = { a.link, ns.Equipamento.Frase(a.melhora) .. " " .. ns.Equipamento.Para() }
  t[#t + 1] = ("Preço: %s   Seu dinheiro: %s"):format(ns.Dinheiro(a.preco), ns.Dinheiro(GetMoney()))
  t[#t + 1] = a.favorito and "|cff60e060Está nos seus favoritos do leilão.|r Abra os favoritos para comprar."
    or "Marque como favorito para achar na janela do leilão sem digitar."
  return table.concat(t, "\n")
end

-- Favoritar é do próprio jogo: o item aparece na lista de favoritos do leilão.
function A.Favoritar(a)
  if not a then return end
  if not C_AuctionHouse.FavoritesAreAvailable() then return "Os favoritos do leilão não estão disponíveis agora." end
  a.favorito = not C_AuctionHouse.IsFavoriteItem(a.itemKey)
  C_AuctionHouse.SetFavoriteItem(a.itemKey, a.favorito)
  return a.favorito and "Marcado nos favoritos do leilão." or "Tirado dos favoritos."
end
